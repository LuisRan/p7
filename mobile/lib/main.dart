import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'campus.dart';
import 'services.dart';
import 'widgets.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    runApp(CampusApp(services: await CampusServices.initialize()));
  } catch (error) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(errorText(error), textAlign: TextAlign.center),
            ),
          ),
        ),
      ),
    );
  }
}

enum CampusTheme {
  guinda('Guinda IPN', Color(0xff721537)),
  azul('Azul ESCOM', Color(0xff104e94));

  const CampusTheme(this.label, this.seed);
  final String label;
  final Color seed;
}

class CampusApp extends StatefulWidget {
  const CampusApp({required this.services, super.key});
  final CampusServices services;

  @override
  State<CampusApp> createState() => _CampusAppState();
}

class _CampusAppState extends State<CampusApp> {
  final messenger = GlobalKey<ScaffoldMessengerState>();
  final events = ValueNotifier<NoticeEvent?>(null);
  late final PushDevices push;
  late final Stream<User?> session;
  late CampusTheme campusTheme;
  late ThemeMode mode;

  @override
  void initState() {
    super.initState();
    final prefs = widget.services.prefs;
    campusTheme = prefs.getString('campusTheme') == 'azul'
        ? CampusTheme.azul
        : CampusTheme.guinda;
    mode =
        ThemeMode.values.asNameMap()[prefs.getString('themeMode')] ??
        ThemeMode.system;
    session = widget.services.auth.authStateChanges();
    push = PushDevices(widget.services, (event) {
      if (event.uid == null) {
        messenger.currentState?.showSnackBar(
          const SnackBar(
            content: Text('Inicia sesión para consultar tu historial.'),
          ),
        );
      } else {
        events.value = event;
      }
    })..start();
  }

  @override
  void dispose() {
    push.dispose();
    events.dispose();
    super.dispose();
  }

  ThemeData theme(Brightness brightness) {
    final colors = ColorScheme.fromSeed(
      seedColor: campusTheme.seed,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Aviso Campus',
      scaffoldMessengerKey: messenger,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: mode,
      home: StreamBuilder<User?>(
        stream: session,
        builder: (context, snapshot) {
          final settings = PopupMenuButton<String>(
            tooltip: 'Tema y apariencia',
            icon: const Icon(Icons.palette_outlined),
            onSelected: (value) {
              final selected = CampusTheme.values.asNameMap()[value];
              if (selected != null) {
                setState(() => campusTheme = selected);
                unawaited(services.prefs.setString('campusTheme', value));
              } else {
                setState(() => mode = ThemeMode.values.byName(value));
                unawaited(services.prefs.setString('themeMode', value));
              }
            },
            itemBuilder: (_) => [
              for (final option in CampusTheme.values)
                CheckedPopupMenuItem(
                  value: option.name,
                  checked: option == campusTheme,
                  child: Text(option.label),
                ),
              const PopupMenuDivider(),
              for (final (option, label) in [
                (ThemeMode.system, 'Según el sistema'),
                (ThemeMode.light, 'Claro'),
                (ThemeMode.dark, 'Oscuro'),
              ])
                CheckedPopupMenuItem(
                  value: option.name,
                  checked: option == mode,
                  child: Text(label),
                ),
            ],
          );
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final user = snapshot.data;
          if (user == null) {
            return Login(services: services, settings: settings);
          }
          return CampusHome(
            key: ValueKey(user.uid),
            services: services,
            user: user,
            push: push,
            events: events,
            settings: settings,
          );
        },
      ),
    );
  }
}

class Login extends StatefulWidget {
  const Login({required this.services, required this.settings, super.key});
  final CampusServices services;
  final Widget settings;

  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  bool registering = false;
  bool busy = false;
  bool obscure = true;
  String? error;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> submit({String? demoEmail}) async {
    if (busy || (demoEmail == null && !form.currentState!.validate())) return;
    final address = demoEmail ?? email.text.trim();
    final secret = demoEmail == null ? password.text : 'AvisoDemo2026!';
    final displayName = name.text.trim();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final services = widget.services;
      if (registering && demoEmail == null) {
        final credential = await services.auth.createUserWithEmailAndPassword(
          email: address,
          password: secret,
        );
        await services.ensureProfile(credential.user!, displayName);
      } else {
        await services.auth.signInWithEmailAndPassword(
          email: address,
          password: secret,
        );
      }
    } catch (failure) {
      if (mounted) {
        setState(() => error = errorText(failure));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Aviso Campus'),
        actions: [widget.settings],
      ),
      body: CampusScroll(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.campaign_outlined,
                    size: 36,
                    color: colors.onPrimaryContainer,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Avisos de tu comunidad',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: colors.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Consulta los comunicados de ESCOM desde tu cuenta.',
                    style: TextStyle(color: colors.onPrimaryContainer),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    registering ? 'Crea tu cuenta' : 'Inicia sesión',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  if (registering) ...[
                    TextFormField(
                      controller: name,
                      enabled: !busy,
                      maxLength: 60,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nombre visible',
                      ),
                      validator: (value) =>
                          value!.trim().isEmpty ? 'Escribe tu nombre.' : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: email,
                    enabled: !busy,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                    ),
                    validator: (value) => !value!.contains('@')
                        ? 'Escribe un correo válido.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: password,
                    enabled: !busy,
                    obscureText: obscure,
                    autofillHints: [
                      registering
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    onFieldSubmitted: (_) => submit(),
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      suffixIcon: IconButton(
                        tooltip: obscure
                            ? 'Mostrar contraseña'
                            : 'Ocultar contraseña',
                        onPressed: () => setState(() => obscure = !obscure),
                        icon: Icon(
                          obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (value) => value!.length < 6
                        ? 'Escribe al menos seis caracteres.'
                        : null,
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    FeedbackText(error!, isError: true),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: busy ? null : () => submit(),
                    child: Text(
                      busy
                          ? 'Conectando…'
                          : registering
                          ? 'Crear cuenta'
                          : 'Entrar',
                    ),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            registering = !registering;
                            error = null;
                          }),
                    child: Text(
                      registering ? 'Ya tengo cuenta' : 'Crear una cuenta',
                    ),
                  ),
                ],
              ),
            ),
            if (demo) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                'Cuentas de demostración',
                style: theme.textTheme.titleSmall,
              ),
              Wrap(
                spacing: 8,
                runSpacing: 2,
                children: [
                  for (final (label, address) in [
                    ('Ana', 'ana@example.test'),
                    ('Bruno', 'bruno@example.test'),
                    ('Administración', 'admin@example.test'),
                  ])
                    OutlinedButton(
                      onPressed: busy ? null : () => submit(demoEmail: address),
                      child: Text(label),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
