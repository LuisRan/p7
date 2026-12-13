import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'composer.dart';
import 'services.dart';
import 'widgets.dart';

class CampusHome extends StatefulWidget {
  const CampusHome({
    required this.services,
    required this.user,
    required this.push,
    required this.events,
    required this.settings,
    super.key,
  });

  final CampusServices services;
  final CampusAccount user;
  final PushDevices push;
  final ValueNotifier<NoticeEvent?> events;
  final Widget settings;

  @override
  State<CampusHome> createState() => _CampusHomeState();
}

class _CampusHomeState extends State<CampusHome> with WidgetsBindingObserver {
  late final Stream<Map<String, dynamic>?> profileUpdates;
  late final Stream<CampusHistory> history;
  Map<String, dynamic>? detail;
  int section = 0;
  bool signingOut = false;
  bool deviceChecked = false;

  @override
  void initState() {
    super.initState();
    final services = widget.services;
    final uid = widget.user.uid;
    profileUpdates = services.profileUpdates(widget.user);
    history = services.historyUpdates(widget.user);
    widget.push.activate(uid);
    widget.events.addListener(handleNotice);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) handleNotice();
    });
  }

  void syncQuietly() {
    unawaited(widget.push.sync().then<void>((_) {}, onError: (Object _) {}));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !signingOut) syncQuietly();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.events.removeListener(handleNotice);
    super.dispose();
  }

  void toast(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  void handleNotice() {
    final event = widget.events.value;
    if (event == null) return;
    widget.events.value = null;
    if (event.uid != widget.user.uid || signingOut) return;
    if (event.open) {
      unawaited(openRemote(event.id));
    } else {
      toast(
        'Hay un aviso disponible.',
        action: SnackBarAction(
          label: 'Consultar',
          onPressed: () => openRemote(event.id),
        ),
      );
    }
  }

  Future<void> openRemote(String? id) async {
    if (!isNoticeId(id)) {
      toast('El aviso no está disponible.');
      return;
    }
    final uid = widget.user.uid;
    try {
      final services = widget.services;
      if (services.currentAccount?.uid != uid) return;
      final notice = await services.remoteNotice(widget.user, id!);
      if (!mounted || services.currentAccount?.uid != uid || signingOut) {
        return;
      }
      if (notice == null) {
        toast('El aviso no está disponible para esta cuenta.');
        return;
      }
      setState(() {
        section = 0;
        detail = notice;
      });
    } catch (error) {
      toast(errorText(error));
    }
  }

  Future<void> logout() async {
    setState(() => signingOut = true);
    try {
      ScaffoldMessenger.of(context).clearSnackBars();
      await widget.push.signOut(widget.user);
    } catch (error) {
      toast(errorText(error));
    } finally {
      if (mounted) setState(() => signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Map<String, dynamic>?>(
    stream: profileUpdates,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (data != null && !deviceChecked) {
        deviceChecked = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !signingOut) syncQuietly();
        });
      }
      final admin = data?['role'] == 'admin';
      final tab = !admin && section > 1 ? 0 : section;
      return Scaffold(
        appBar: AppBar(
          leading: detail == null
              ? null
              : BackButton(onPressed: () => setState(() => detail = null)),
          title: Text(detail == null ? 'Aviso Campus' : 'Aviso'),
          actions: [
            widget.settings,
            IconButton(
              tooltip: 'Cerrar sesión',
              icon: const Icon(Icons.logout),
              onPressed: signingOut ? null : logout,
            ),
          ],
        ),
        body: switch ((data, tab, detail)) {
          (null, _, _) when snapshot.hasError => CampusScroll(
            child: FeedbackText(errorText(snapshot.error!), isError: true),
          ),
          (null, _, _)
              when snapshot.connectionState == ConnectionState.waiting =>
            const Center(child: CircularProgressIndicator()),
          (null, _, _) => CampusScroll(
            child: ProfileEditor(
              user: widget.user,
              onSave: (name) => widget.services.saveProfile(
                widget.user,
                name,
                creating: true,
              ),
            ),
          ),
          (_, 0, final current?) => CampusScroll(
            child: NoticeDetail(data: current),
          ),
          (_, 0, _) => CampusScroll(
            child: Inbox(
              history: history,
              onOpen: (notice) {
                if (!signingOut &&
                    widget.services.currentAccount?.uid == widget.user.uid) {
                  setState(() => detail = notice);
                }
              },
            ),
          ),
          (final profileData?, 1, _) => CampusScroll(
            child: ProfileEditor(
              user: widget.user,
              data: profileData,
              onSave: (name) => widget.services.saveProfile(
                widget.user,
                name,
                creating: false,
              ),
              requestPermission: selfHosted
                  ? null
                  : () => widget.push.sync(ask: true),
            ),
          ),
          _ => CampusScroll(
            child: Composer(
              key: ValueKey(widget.user.uid),
              services: widget.services,
              user: widget.user,
            ),
          ),
        },
        bottomNavigationBar: data == null
            ? null
            : NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: (index) => setState(() {
                  detail = null;
                  section = index;
                }),
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.inbox_outlined),
                    selectedIcon: Icon(Icons.inbox),
                    label: 'Historial',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.person_outline),
                    selectedIcon: Icon(Icons.person),
                    label: 'Perfil',
                  ),
                  if (admin)
                    const NavigationDestination(
                      icon: Icon(Icons.send_outlined),
                      selectedIcon: Icon(Icons.send),
                      label: 'Enviar',
                    ),
                ],
              ),
      );
    },
  );
}

String displayTime(Object? value, BuildContext context) {
  final date = switch (value) {
    Timestamp timestamp => timestamp.toDate().toLocal(),
    String encoded => DateTime.tryParse(encoded)?.toLocal(),
    _ => null,
  };
  if (date == null) return 'Sincronizando';
  final local = MaterialLocalizations.of(context);
  return '${local.formatCompactDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

class Inbox extends StatelessWidget {
  const Inbox({required this.history, required this.onOpen, super.key});
  final Stream<CampusHistory> history;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  Widget build(BuildContext context) => StreamBuilder<CampusHistory>(
    stream: history,
    builder: (context, snapshot) {
      final theme = Theme.of(context);
      final docs = snapshot.data?.notices;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Historial de avisos',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (snapshot.data?.fromCache == true)
            const FeedbackText(
              selfHosted
                  ? 'Mostrando la copia del dispositivo mientras vuelve la conexión.'
                  : 'Mostrando la copia del dispositivo mientras Firestore se sincroniza.',
            ),
          const SizedBox(height: 16),
          if (snapshot.hasError)
            FeedbackText(errorText(snapshot.error!), isError: true)
          else if (docs == null)
            const Center(child: CircularProgressIndicator())
          else if (docs.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(Icons.inbox_outlined, size: 34),
                    SizedBox(height: 12),
                    Text('Aún no tienes avisos'),
                  ],
                ),
              ),
            )
          else
            for (final doc in docs)
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: const Icon(Icons.campaign_outlined),
                  title: Text(doc['title'] as String),
                  subtitle: Text(displayTime(doc['createdAt'], context)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onOpen(doc),
                ),
              ),
        ],
      );
    },
  );
}

class NoticeDetail extends StatelessWidget {
  const NoticeDetail({required this.data, super.key});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          data['title'] as String,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          displayTime(data['createdAt'], context),
          style: theme.textTheme.labelLarge,
        ),
        if (data['wearAcknowledgedAt'] case final String acknowledgedAt) ...[
          const SizedBox(height: 8),
          Text('Confirmado desde el reloj · ${displayTime(acknowledgedAt, context)}'),
        ],
        const SizedBox(height: 20),
        const Divider(),
        const SizedBox(height: 12),
        SelectableText(
          data['body'] as String,
          style: theme.textTheme.bodyLarge,
        ),
      ],
    );
  }
}

class ProfileEditor extends StatefulWidget {
  const ProfileEditor({
    required this.user,
    required this.onSave,
    this.data,
    this.requestPermission,
    super.key,
  });
  final CampusAccount user;
  final Future<void> Function(String) onSave;
  final Map<String, dynamic>? data;
  final Future<String> Function()? requestPermission;

  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  late final name = TextEditingController(
    text: widget.data?['displayName'] as String?,
  );
  bool busy = false;
  bool failed = false;
  String? feedback;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> run(Future<String> Function() action) async {
    setState(() {
      feedback = null;
      busy = true;
      failed = false;
    });
    try {
      final message = await action();
      if (mounted) setState(() => feedback = message);
    } catch (error) {
      if (mounted) {
        setState(() {
          feedback = errorText(error);
          failed = true;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String> save() async {
    final value = name.text.trim();
    if (value.isEmpty) throw ServiceError('Escribe tu nombre.');
    await widget.onSave(value);
    return 'Nombre actualizado.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final exists = widget.data != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          exists ? 'Mi perfil' : 'Completa tu perfil',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(widget.user.email ?? '', style: theme.textTheme.bodyLarge),
        if (exists)
          Text(
            widget.data!['role'] == 'admin' ? 'Administración' : 'Estudiante',
            style: theme.textTheme.labelLarge,
          ),
        const SizedBox(height: 24),
        TextField(
          controller: name,
          enabled: !busy,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nombre visible'),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: busy ? null : () => run(save),
          child: Text(exists ? 'Guardar cambios' : 'Crear perfil'),
        ),
        if (selfHosted) ...[
          const SizedBox(height: 24),
          const Text(
            'Los avisos se actualizan en el historial al conectarse al servidor.',
          ),
        ],
        if (widget.requestPermission case final permission?) ...[
          const SizedBox(height: 24),
          Text('Notificaciones', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text(
            'Actívalas para recibir un aviso del sistema. El historial sigue disponible si el permiso está desactivado.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: busy ? null : () => run(permission),
            icon: const Icon(Icons.notifications_outlined),
            label: const Text('Activar o comprobar permiso'),
          ),
        ],
        if (feedback != null) ...[
          const SizedBox(height: 12),
          FeedbackText(feedback!, isError: failed),
        ],
      ],
    );
  }
}
