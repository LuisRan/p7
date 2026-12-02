import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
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
  final User user;
  final PushDevices push;
  final ValueNotifier<NoticeEvent?> events;
  final Widget settings;

  @override
  State<CampusHome> createState() => _CampusHomeState();
}

class _CampusHomeState extends State<CampusHome> with WidgetsBindingObserver {
  late final DocumentReference<Map<String, dynamic>> profile;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> profileUpdates;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> history;
  Map<String, dynamic>? detail;
  int section = 0;
  bool signingOut = false;

  @override
  void initState() {
    super.initState();
    final services = widget.services;
    final uid = widget.user.uid;
    profile = services.profile(uid);
    profileUpdates = profile.snapshots();
    history = services
        .inbox(uid)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots(includeMetadataChanges: true);
    widget.push.activate(uid);
    widget.events.addListener(handleNotice);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        handleNotice();
        syncQuietly();
      }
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
      final user = services.auth.currentUser;
      if (user?.uid != uid) return;
      await user!.reload().timeout(const Duration(seconds: 10));
      final doc = await services
          .inbox(uid)
          .doc(id)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
      if (!mounted || services.auth.currentUser?.uid != uid || signingOut) {
        return;
      }
      if (!doc.exists) {
        toast('El aviso no está disponible para esta cuenta.');
        return;
      }
      setState(() {
        section = 0;
        detail = doc.data();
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
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: profileUpdates,
        builder: (context, snapshot) {
          final data = snapshot.data?.data();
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
              (null, _, _) when !snapshot.hasData => const Center(
                child: CircularProgressIndicator(),
              ),
              (null, _, _) => CampusScroll(
                child: ProfileEditor(
                  profile: profile,
                  email: widget.user.email,
                ),
              ),
              (_, 0, final current?) => CampusScroll(
                child: NoticeDetail(data: current),
              ),
              (_, 0, _) => CampusScroll(
                child: Inbox(
                  history: history,
                  onOpen: (notice) => setState(() => detail = notice),
                ),
              ),
              (final profileData?, 1, _) => CampusScroll(
                child: ProfileEditor(
                  profile: profile,
                  email: widget.user.email,
                  data: profileData,
                  requestPermission: () => widget.push.sync(ask: true),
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
  if (value is! Timestamp) return 'Sincronizando';
  final date = value.toDate().toLocal();
  final local = MaterialLocalizations.of(context);
  return '${local.formatCompactDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

class Inbox extends StatelessWidget {
  const Inbox({required this.history, required this.onOpen, super.key});
  final Stream<QuerySnapshot<Map<String, dynamic>>> history;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: history,
    builder: (context, snapshot) {
      final theme = Theme.of(context);
      final docs = snapshot.data?.docs;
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
          if (snapshot.data?.metadata.isFromCache == true)
            const FeedbackText(
              'Mostrando la copia del dispositivo mientras Firestore se sincroniza.',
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
                  title: Text(doc.get('title') as String),
                  subtitle: Text(displayTime(doc.get('createdAt'), context)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onOpen(doc.data()),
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
    required this.profile,
    required this.email,
    this.data,
    this.requestPermission,
    super.key,
  });
  final DocumentReference<Map<String, dynamic>> profile;
  final String? email;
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
    final profile = widget.profile;
    if (widget.data == null) {
      await profile
          .set({'displayName': value, 'role': 'user'})
          .timeout(const Duration(seconds: 12));
    } else {
      await profile
          .update({'displayName': value})
          .timeout(const Duration(seconds: 12));
    }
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
        Text(widget.email ?? '', style: theme.textTheme.bodyLarge),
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
