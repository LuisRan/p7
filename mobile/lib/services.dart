import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

part 'hosted_session.dart';

const selfHosted = bool.fromEnvironment('SELF_HOSTED');
const demo = !selfHosted && bool.fromEnvironment('DEMO', defaultValue: true);
const _project = String.fromEnvironment('FIREBASE_PROJECT_ID');
const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
const _senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
const _backend = String.fromEnvironment('BACKEND_URL');
const _hostOverride = String.fromEnvironment('EMULATOR_HOST');
const _androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
const _iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');
const _iosApiKey = String.fromEnvironment('FIREBASE_IOS_API_KEY');

String get _demoHost => _hostOverride.isNotEmpty
    ? _hostOverride
    : Platform.isAndroid
    ? '10.0.2.2'
    : '127.0.0.1';

String randomKey() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

bool isNoticeId(String? id) =>
    id != null && RegExp(r'^[a-f0-9]{64}$').hasMatch(id);

class ServiceError implements Exception {
  ServiceError(this.message, [this.status]);
  final String message;
  final int? status;
}

String errorText(Object error) {
  if (error is ServiceError) return error.message;
  if (error is TimeoutException ||
      error is SocketException ||
      error is http.ClientException) {
    return 'No hay conexión con el servicio. Intenta de nuevo.';
  }
  if (error is FirebaseException) {
    return switch (error.code) {
      'email-already-in-use' => 'Ya existe una cuenta con ese correo.',
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' => 'Correo o contraseña incorrectos.',
      'invalid-email' => 'Revisa el formato del correo.',
      'weak-password' => 'Usa una contraseña de al menos seis caracteres.',
      'too-many-requests' => 'Demasiados intentos. Espera y vuelve a intentar.',
      'network-request-failed' ||
      'unavailable' => 'Servicio sin conexión. Intenta de nuevo.',
      'permission-denied' => 'Tu cuenta no tiene acceso a este recurso.',
      'user-disabled' || 'user-token-expired' =>
        'La sesión dejó de ser válida. Vuelve a iniciar sesión.',
      _ => 'No se pudo completar la operación. Intenta de nuevo.',
    };
  }
  return 'No se pudo completar la operación. Intenta de nuevo.';
}

class CampusAccount {
  const CampusAccount(this.uid, this.email);

  factory CampusAccount.fromFirebase(User user) =>
      CampusAccount(user.uid, user.email);

  final String uid;
  final String? email;
}

class CampusHistory {
  const CampusHistory(this.notices, {required this.fromCache});

  final List<Map<String, dynamic>> notices;
  final bool fromCache;
}

class CampusServices {
  CampusServices(this.prefs, this.baseUrl);

  _HostedSession? _hosted;

  final SharedPreferences prefs;
  final Uri baseUrl;
  FirebaseAuth get auth => FirebaseAuth.instance;
  FirebaseFirestore get db => FirebaseFirestore.instance;

  CampusAccount? get currentAccount {
    if (_hosted case final hosted?) return hosted.account;
    final user = auth.currentUser;
    return user == null ? null : CampusAccount.fromFirebase(user);
  }

  Stream<CampusAccount?> sessionChanges() {
    if (_hosted case final hosted?) return hosted.sessionChanges();
    return auth.authStateChanges().map(
      (user) => user == null ? null : CampusAccount.fromFirebase(user),
    );
  }

  Future<void> signIn(String email, String password) async {
    if (_hosted case final hosted?) {
      await hosted.authenticate(email, password);
      return;
    }
    await auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> register(String email, String password, String name) async {
    if (_hosted case final hosted?) {
      await hosted.authenticate(email, password, displayName: name);
      return;
    }
    final credential = await auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    await ensureProfile(credential.user!, name);
  }

  static Future<CampusServices> initialize() async {
    if (selfHosted) {
      final backend = Uri.tryParse(_backend);
      if (backend == null ||
          backend.userInfo.isNotEmpty ||
          backend.hasQuery ||
          backend.hasFragment ||
          backend.host.isEmpty ||
          (backend.scheme != 'https' &&
              !(backend.scheme == 'http' &&
                  const [
                    '127.0.0.1',
                    'localhost',
                    '10.0.2.2',
                  ].contains(backend.host)))) {
        throw ServiceError('Configura la URL del servidor o del túnel SSH.');
      }
      final services = CampusServices(
        await SharedPreferences.getInstance(),
        backend,
      );
      services._hosted = _HostedSession(services);
      await services._hosted!.restore();
      return services;
    }
    final appId = Platform.isAndroid ? _androidAppId : _iosAppId;
    final apiKey = Platform.isIOS && _iosApiKey.isNotEmpty
        ? _iosApiKey
        : _apiKey;
    final backend = Uri.tryParse(_backend);
    if (!demo &&
        (_project.isEmpty ||
            apiKey.isEmpty ||
            _senderId.isEmpty ||
            appId.isEmpty ||
            backend?.scheme != 'https' ||
            backend?.host.isEmpty != false)) {
      throw ServiceError(
        'Revisa la configuración de Firebase y la URL HTTPS del servidor.',
      );
    }
    await Firebase.initializeApp(
      options: FirebaseOptions(
        projectId: demo ? 'demo-aviso-campus' : _project,
        // Firebase Installations on iOS requires 39 URL-safe characters starting with A.
        apiKey: demo ? 'AVISO_CAMPUS_EMULATOR_ONLY_____________' : apiKey,
        appId: demo
            ? '1:100000000001:${Platform.isAndroid ? 'android' : 'ios'}:0123456789abcdef'
            : appId,
        messagingSenderId: demo ? '100000000001' : _senderId,
        iosBundleId: Platform.isIOS ? 'mx.ipn.escom.avisoCampus' : null,
      ),
    );
    final services = CampusServices(
      await SharedPreferences.getInstance(),
      demo ? Uri.parse('http://$_demoHost:8787') : backend!,
    );
    if (demo) {
      await services.auth.useAuthEmulator(
        _demoHost,
        9099,
        automaticHostMapping: false,
      );
      services.db.useFirestoreEmulator(
        _demoHost,
        8080,
        automaticHostMapping: false,
      );
    }
    return services;
  }

  DocumentReference<Map<String, dynamic>> profile(String uid) =>
      db.collection('profiles').doc(uid);
  CollectionReference<Map<String, dynamic>> inbox(String uid) =>
      profile(uid).collection('inbox');

  Future<void> ensureProfile(User user, [String? name]) async {
    final ref = profile(user.uid);
    final existing = await ref.get(const GetOptions(source: Source.server));
    if (!existing.exists) {
      final displayName = name ?? 'Estudiante';
      await ref.set({'displayName': displayName, 'role': 'user'});
    }
  }

  Stream<Map<String, dynamic>?> profileUpdates(CampusAccount account) {
    if (_hosted case final hosted?) return hosted.profileUpdates(account);
    return profile(account.uid).snapshots().map((snapshot) => snapshot.data());
  }

  Stream<CampusHistory> historyUpdates(CampusAccount account) {
    if (_hosted case final hosted?) return hosted.historyUpdates(account);
    return inbox(account.uid)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => CampusHistory(
            snapshot.docs.map((doc) => doc.data()).toList(),
            fromCache: snapshot.metadata.isFromCache,
          ),
        );
  }

  Future<void> saveProfile(
    CampusAccount account,
    String name, {
    required bool creating,
  }) async {
    if (_hosted case final hosted?) {
      await hosted.saveProfile(account, name);
    } else if (creating) {
      await profile(account.uid)
          .set({'displayName': name, 'role': 'user'})
          .timeout(const Duration(seconds: 12));
    } else {
      await profile(
        account.uid,
      ).update({'displayName': name}).timeout(const Duration(seconds: 12));
    }
  }

  Future<Map<String, dynamic>?> remoteNotice(
    CampusAccount account,
    String id,
  ) async {
    if (_hosted != null) {
      return request(account, 'GET', '/v1/inbox/$id');
    }
    final user = auth.currentUser;
    if (user?.uid != account.uid) return null;
    await user!.reload().timeout(const Duration(seconds: 10));
    final snapshot = await inbox(account.uid)
        .doc(id)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 10));
    return snapshot.data();
  }

  Future<Map<String, dynamic>> request(
    CampusAccount account,
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) async {
    if (_hosted case final hosted?) {
      return hosted.request(
        account,
        method,
        path,
        body: body,
        idempotencyKey: idempotencyKey,
      );
    }
    final user = auth.currentUser;
    if (user == null || user.uid != account.uid) {
      throw ServiceError('La sesión cambió.', 401);
    }
    final token = await user.getIdToken();
    if (token == null || auth.currentUser?.uid != account.uid) {
      throw ServiceError('La sesión cambió.', 401);
    }
    final result = await _jsonRequest(
      method,
      path,
      token: token,
      body: body,
      idempotencyKey: idempotencyKey,
    );
    if (auth.currentUser?.uid != account.uid) {
      throw ServiceError('La sesión cambió.', 401);
    }
    return result;
  }

  Future<Map<String, dynamic>> _jsonRequest(
    String method,
    String path, {
    String? token,
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) async {
    final prefix = selfHosted
        ? baseUrl.path.replaceFirst(RegExp(r'/+$'), '')
        : '';
    final req = http.Request(method, baseUrl.replace(path: '$prefix$path'))
      ..followRedirects = false;
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (idempotencyKey != null) req.headers['Idempotency-Key'] = idempotencyKey;
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }

    final client = http.Client();
    try {
      final response = await client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 204) return {};
      Map<String, dynamic>? data;
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) data = decoded;
      } on FormatException {
        if (response.statusCode == 200) rethrow;
      }
      if (response.statusCode != 200) {
        throw ServiceError(
          data?['error'] as String? ?? 'Error de servicio.',
          response.statusCode,
        );
      }
      if (data == null) throw const FormatException();
      return data;
    } on FormatException {
      throw ServiceError('El servidor devolvió una respuesta inválida.');
    } finally {
      client.close();
    }
  }
}

class NoticeEvent {
  NoticeEvent(this.id, this.uid, {required this.open});
  final String? id;
  final String? uid;
  final bool open;
}

class PushDevices {
  PushDevices(this.services, this.onNotice);

  final CampusServices services;
  final void Function(NoticeEvent) onNotice;
  final subscriptions = <StreamSubscription<dynamic>>[];
  Future<void> _pending = Future.value();
  String? _activeUid;

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  void start() {
    if (demo || selfHosted) return;
    subscriptions.add(
      FirebaseMessaging.onMessage.listen((message) => _notify(message, false)),
    );
    subscriptions.add(
      FirebaseMessaging.onMessageOpenedApp.listen(
        (message) => _notify(message, true),
      ),
    );
    subscriptions.add(
      _messaging.onTokenRefresh.listen(
        (_) => unawaited(sync().then<void>((_) {}, onError: (Object _) {})),
        onError: (Object _) {},
      ),
    );
    unawaited(
      services.auth
          .authStateChanges()
          .first
          .then((_) => _messaging.getInitialMessage())
          .then((message) {
            if (message != null) _notify(message, true);
          })
          .catchError((Object _) {}),
    );
  }

  void _notify(RemoteMessage message, bool open) {
    final id = message.data['noticeId'];
    onNotice(
      NoticeEvent(
        id is String ? id : null,
        services.auth.currentUser?.uid,
        open: open,
      ),
    );
  }

  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  void activate(String uid) {
    _activeUid = uid;
  }

  Future<String> sync({bool ask = false}) => _serialize(() async {
    if (selfHosted) return 'Los avisos se sincronizan al abrir el historial.';
    if (demo && !ask) return 'Historial activo en la demo.';
    final user = services.auth.currentUser;
    if (user == null || user.uid != _activeUid) {
      return 'Inicia sesión para activar avisos.';
    }
    final messaging = _messaging;
    final settings = ask
        ? await messaging.requestPermission(
            alert: true,
            badge: false,
            sound: true,
          )
        : await messaging.getNotificationSettings();
    final state = settings.authorizationStatus;
    final enable =
        state == AuthorizationStatus.authorized ||
        state == AuthorizationStatus.provisional;
    if (demo) {
      return enable
          ? 'Permiso del sistema concedido. Esta demo entrega al historial.'
          : 'Permiso sin conceder. Puedes consultar el historial o activarlo en Ajustes.';
    }
    final prefs = services.prefs;
    final stored = prefs.getString('installation');
    if (!enable) {
      await messaging.setAutoInitEnabled(false);
      if (stored != null) {
        await services.request(
          CampusAccount.fromFirebase(user),
          'DELETE',
          '/v1/devices/$stored',
        );
      }
      return 'Permiso sin conceder. Puedes consultar el historial o activarlo en Ajustes.';
    }
    if (Platform.isIOS && await messaging.getAPNSToken() == null) {
      return 'APNs aún no está disponible. Reintenta cuando el dispositivo tenga conexión.';
    }
    await messaging.setAutoInitEnabled(true);
    final token = await messaging.getToken();
    if (token == null) {
      return 'No se obtuvo un token de notificaciones. Reintenta más tarde.';
    }
    if (user.uid != _activeUid) return 'La cuenta cambió.';
    final installation = stored ?? randomKey();
    if (stored == null) await prefs.setString('installation', installation);
    await services.request(
      CampusAccount.fromFirebase(user),
      'PUT',
      '/v1/devices/$installation',
      body: {
        'token': token,
        'platform': Platform.isAndroid ? 'android' : 'ios',
      },
    );
    return 'Dispositivo vinculado para recibir avisos.';
  });

  Future<void> signOut(CampusAccount user) => _serialize(() async {
    _activeUid = null;
    try {
      if (services._hosted case final hosted?) {
        await hosted.signOut(user);
        return;
      }
      final installation = services.prefs.getString('installation');
      if (!demo && installation != null) {
        try {
          await services.request(user, 'DELETE', '/v1/devices/$installation');
        } on ServiceError catch (error) {
          if (error.status != 401) rethrow;
        }
      }
      if (!demo) await _messaging.setAutoInitEnabled(false);
      await services.auth.signOut();
    } catch (_) {
      _activeUid = user.uid;
      rethrow;
    }
  });

  void dispose() {
    for (final subscription in subscriptions) {
      unawaited(subscription.cancel());
    }
  }
}
