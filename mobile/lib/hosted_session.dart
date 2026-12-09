part of 'services.dart';

class _HostedSession {
  _HostedSession(this.services);

  static const _vault = MethodChannel('mx.ipn.escom.aviso_campus/session');
  static const _pollInterval = Duration(seconds: 12);

  final CampusServices services;
  final _changes = StreamController<CampusAccount?>.broadcast();
  CampusAccount? account;
  String? _token;

  Stream<CampusAccount?> sessionChanges() async* {
    yield account;
    yield* _changes.stream;
  }

  CampusAccount _readAccount(Map<String, dynamic> data) =>
      CampusAccount(data['uid'] as String, data['email'] as String);

  Future<void> restore() async {
    final stored = await _vault.invokeMethod<String>('read');
    if (stored == null) return;
    final data = jsonDecode(stored) as Map<String, dynamic>;
    final expiresAt = data['expiresAt'] as int;
    if (data['server'] != services.baseUrl.toString() ||
        DateTime.now().millisecondsSinceEpoch >= expiresAt * 1000) {
      await _vault.invokeMethod<void>('clear');
      return;
    }
    account = _readAccount(data['user'] as Map<String, dynamic>);
    _token = data['token'] as String;
    try {
      final result = await services
          ._jsonRequest('GET', '/v1/auth/session', token: _token)
          .timeout(const Duration(seconds: 4));
      final validated = _readAccount(result['user'] as Map<String, dynamic>);
      if (validated.uid != account!.uid) await _clear();
    } on ServiceError catch (error) {
      if (error.status == 401) await _clear();
    } on TimeoutException {
      // Allow the previously authenticated account to open cached history.
    } on SocketException {
      // The server will validate the token when the connection returns.
    } on http.ClientException {
      // The server will validate the token when the connection returns.
    }
  }

  Future<void> authenticate(
    String email,
    String password, {
    String? displayName,
  }) async {
    final result = await services._jsonRequest(
      'POST',
      displayName == null ? '/v1/auth/login' : '/v1/auth/register',
      body: {'email': email, 'password': password, 'displayName': ?displayName},
    );
    final user = _readAccount(result['user'] as Map<String, dynamic>);
    await _vault.invokeMethod<void>(
      'write',
      jsonEncode({...result, 'server': services.baseUrl.toString()}),
    );
    _token = result['token'] as String;
    account = user;
    _changes.add(user);
  }

  Future<Map<String, dynamic>> request(
    CampusAccount user,
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? idempotencyKey,
  }) async {
    final token = _token;
    if (token == null || !identical(account, user)) {
      throw ServiceError('La sesión cambió.', 401);
    }
    try {
      final data = await services._jsonRequest(
        method,
        path,
        token: token,
        body: body,
        idempotencyKey: idempotencyKey,
      );
      if (_token != token || !identical(account, user)) {
        throw ServiceError('La sesión cambió.', 401);
      }
      return data;
    } on ServiceError catch (error) {
      if (error.status == 401 && _token == token) await _clear();
      rethrow;
    }
  }

  String _cacheKey(CampusAccount user, String resource) =>
      'hosted.${services.baseUrl}.${user.uid}.$resource';

  Stream<Map<String, dynamic>?> profileUpdates(CampusAccount user) =>
      _watch(user, '/v1/profile', 'profile').map((snapshot) => snapshot.$1);

  Stream<CampusHistory> historyUpdates(CampusAccount user) =>
      _watch(user, '/v1/inbox', 'inbox').map((snapshot) {
        final records = snapshot.$1?['notices'] as List<dynamic>? ?? [];
        return CampusHistory(
          records.cast<Map<String, dynamic>>(),
          fromCache: snapshot.$2,
        );
      });

  Stream<(Map<String, dynamic>?, bool)> _watch(
    CampusAccount user,
    String path,
    String resource,
  ) async* {
    final key = _cacheKey(user, resource);
    if (_cached(key) case final cached?) yield (cached, true);
    while (identical(account, user)) {
      try {
        final data = await request(user, 'GET', path);
        await services.prefs.setString(key, jsonEncode(data));
        if (identical(account, user)) yield (data, false);
      } on ServiceError catch (error) {
        if (error.status == 401) return;
        if (error.status != null &&
            error.status! < 500 &&
            error.status != 429) {
          rethrow;
        }
        if (identical(account, user)) yield (_cached(key), true);
      } on TimeoutException {
        if (identical(account, user)) yield (_cached(key), true);
      } on SocketException {
        if (identical(account, user)) yield (_cached(key), true);
      } on http.ClientException {
        if (identical(account, user)) yield (_cached(key), true);
      }
      await Future<void>.delayed(_pollInterval);
    }
  }

  Map<String, dynamic>? _cached(String key) {
    final value = services.prefs.getString(key);
    return value == null ? null : jsonDecode(value) as Map<String, dynamic>;
  }

  Future<void> saveProfile(CampusAccount user, String name) async {
    final data = await request(
      user,
      'PATCH',
      '/v1/profile',
      body: {'displayName': name},
    );
    await services.prefs.setString(
      _cacheKey(user, 'profile'),
      jsonEncode(data),
    );
  }

  Future<void> signOut(CampusAccount user) async {
    try {
      await request(user, 'POST', '/v1/auth/logout');
    } on ServiceError catch (error) {
      if (error.status != 401) rethrow;
    }
    if (identical(account, user)) await _clear();
  }

  Future<void> _clear() async {
    final previous = account;
    account = null;
    _token = null;
    try {
      await _vault.invokeMethod<void>('clear');
      if (previous != null) {
        await services.prefs.remove(_cacheKey(previous, 'profile'));
        await services.prefs.remove(_cacheKey(previous, 'inbox'));
      }
    } finally {
      if (previous != null) _changes.add(null);
    }
  }
}
