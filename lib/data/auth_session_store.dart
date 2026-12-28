import 'package:sqflite/sqflite.dart';

class AuthSession {
  const AuthSession({
    required this.userId,
    required this.email,
    this.displayName = '',
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    this.isAdmin = false,
  });

  final String userId;
  final String email;
  final String displayName;
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final bool isAdmin;

  String get resolvedDisplayName {
    final trimmed = displayName.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    final atIndex = email.indexOf('@');
    if (atIndex > 0) {
      return email.substring(0, atIndex);
    }
    return email;
  }

  bool isExpiringSoon(DateTime now) {
    return expiresAt.toUtc().isBefore(
      now.toUtc().add(const Duration(seconds: 60)),
    );
  }

  AuthSession copyWith({
    String? userId,
    String? email,
    String? displayName,
    String? accessToken,
    String? refreshToken,
    DateTime? expiresAt,
    bool? isAdmin,
  }) {
    return AuthSession(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      isAdmin: isAdmin ?? this.isAdmin,
    );
  }
}

abstract class AuthSessionStore {
  Future<AuthSession?> load();

  Future<void> save(AuthSession session);

  Future<void> clear();
}

class SqliteAuthSessionStore implements AuthSessionStore {
  const SqliteAuthSessionStore(this.db);

  final Database db;

  @override
  Future<AuthSession?> load() async {
    final rows = await db.query('auth_session', where: 'id = 1', limit: 1);
    if (rows.isEmpty) {
      return null;
    }
    final row = rows.first;
    return AuthSession(
      userId: row['user_id']! as String,
      email: row['email']! as String,
      displayName: (row['display_name'] as String?) ?? '',
      accessToken: row['access_token']! as String,
      refreshToken: row['refresh_token']! as String,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        row['expires_at']! as int,
        isUtc: true,
      ),
      isAdmin: (row['is_admin']! as int) == 1,
    );
  }

  @override
  Future<void> save(AuthSession session) async {
    await db.insert('auth_session', {
      'id': 1,
      'user_id': session.userId,
      'email': session.email,
      'display_name': session.displayName,
      'access_token': session.accessToken,
      'refresh_token': session.refreshToken,
      'expires_at': session.expiresAt.toUtc().millisecondsSinceEpoch,
      'is_admin': session.isAdmin ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> clear() async {
    await db.delete('auth_session', where: 'id = 1');
  }
}

class MemoryAuthSessionStore implements AuthSessionStore {
  MemoryAuthSessionStore([this._session]);

  AuthSession? _session;

  @override
  Future<AuthSession?> load() async => _session;

  @override
  Future<void> save(AuthSession session) async {
    _session = session;
  }

  @override
  Future<void> clear() async {
    _session = null;
  }
}
