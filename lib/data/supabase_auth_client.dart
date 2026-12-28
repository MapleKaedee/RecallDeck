import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_session_store.dart';

class AuthOfflineException implements Exception {
  const AuthOfflineException([this.message = 'No internet connection.']);

  final String message;

  @override
  String toString() => 'AuthOfflineException: $message';
}

class AuthApiException implements Exception {
  const AuthApiException(this.message, {this.statusCode, this.errorCode});

  final int? statusCode;
  final String? errorCode;
  final String message;

  bool get isEmailNotConfirmed {
    final code = errorCode?.trim().toLowerCase();
    if (code == 'email_not_confirmed') {
      return true;
    }
    return message.toLowerCase().contains('email not confirmed');
  }

  @override
  String toString() => 'AuthApiException($statusCode): $message';
}

class SignUpOutcome {
  const SignUpOutcome({
    this.session,
    required this.requiresEmailConfirmation,
    required this.email,
  });

  final AuthSession? session;
  final bool requiresEmailConfirmation;
  final String email;
}

class SupabaseAuthClient {
  SupabaseAuthClient({
    required String baseUrl,
    required this.publishableKey,
    AuthSessionStore? sessionStore,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 12),
    DateTime Function()? clock,
  }) : baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), ''),
       sessionStore = sessionStore ?? MemoryAuthSessionStore(),
       _httpClient = httpClient ?? http.Client(),
       _clock = clock ?? DateTime.now;

  final String baseUrl;
  final String publishableKey;
  final AuthSessionStore sessionStore;
  final http.Client _httpClient;
  final Duration timeout;
  final DateTime Function() _clock;

  Map<String, String> _baseHeaders({String? bearerToken}) {
    final headers = <String, String>{
      'apikey': publishableKey,
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    if (bearerToken != null && bearerToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $bearerToken';
    } else if (!publishableKey.startsWith('sb_')) {
      headers['Authorization'] = 'Bearer $publishableKey';
    }
    return headers;
  }

  Future<AuthSession?> loadStoredSession() => sessionStore.load();

  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim();
    final uri = Uri.parse('$baseUrl/auth/v1/token')
        .replace(queryParameters: const {'grant_type': 'password'});
    final json = await _sendJsonPost(
      uri,
      body: {'email': trimmedEmail, 'password': password},
    );
    final session = await _sessionFromTokenResponse(
      json,
      fallbackEmail: trimmedEmail,
    );
    await sessionStore.save(session);
    return session;
  }

  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
    String displayName = '',
  }) async {
    final trimmedEmail = email.trim();
    final trimmedName = displayName.trim();
    final uri = Uri.parse('$baseUrl/auth/v1/signup');
    final body = <String, Object?>{
      'email': trimmedEmail,
      'password': password,
      if (trimmedName.isNotEmpty) 'data': {'display_name': trimmedName},
    };
    final json = await _sendJsonPost(uri, body: body);
    final accessToken = json['access_token'];
    if (accessToken is String && accessToken.isNotEmpty) {
      final session = await _sessionFromTokenResponse(
        json,
        fallbackEmail: trimmedEmail,
        fallbackDisplayName: trimmedName,
      );
      await sessionStore.save(session);
      return SignUpOutcome(
        session: session,
        requiresEmailConfirmation: false,
        email: trimmedEmail,
      );
    }
    final rawIdentities =
        json['identities'] ??
        (json['user'] is Map ? (json['user'] as Map)['identities'] : null);
    if (rawIdentities is List && rawIdentities.isEmpty) {
      throw const AuthApiException(
        'An account with this email already exists. Please sign in instead.',
        errorCode: 'user_already_exists',
      );
    }
    return SignUpOutcome(
      session: null,
      requiresEmailConfirmation: true,
      email: trimmedEmail,
    );
  }

  Future<AuthSession> verifySignupOtp({
    required String email,
    required String token,
  }) async {
    final trimmedEmail = email.trim();
    final normalizedToken = token.replaceAll(RegExp(r'\s+'), '');
    final uri = Uri.parse('$baseUrl/auth/v1/verify');
    final json = await _sendJsonPost(
      uri,
      body: {
        'email': trimmedEmail,
        'token': normalizedToken,
        'type': 'signup',
      },
    );
    final session = await _sessionFromTokenResponse(
      json,
      fallbackEmail: trimmedEmail,
    );
    await sessionStore.save(session);
    return session;
  }

  Future<void> resendSignupOtp({required String email}) async {
    final uri = Uri.parse('$baseUrl/auth/v1/resend');
    await _sendJsonPost(
      uri,
      body: {'type': 'signup', 'email': email.trim()},
      allowEmptyResponse: true,
    );
  }

  Future<AuthSession> refreshSession(AuthSession current) async {
    final uri = Uri.parse('$baseUrl/auth/v1/token')
        .replace(queryParameters: const {'grant_type': 'refresh_token'});
    final json = await _sendJsonPost(
      uri,
      body: {'refresh_token': current.refreshToken},
    );
    final session = await _sessionFromTokenResponse(
      json,
      fallbackUserId: current.userId,
      fallbackEmail: current.email,
      fallbackDisplayName: current.displayName,
    );
    await sessionStore.save(session);
    return session;
  }

  Future<AuthSession> ensureValidSession(AuthSession current) async {
    if (current.isExpiringSoon(_clock().toUtc())) {
      return refreshSession(current);
    }
    return current;
  }

  Future<bool> fetchIsAdmin({
    required String userId,
    required String accessToken,
  }) async {
    final uri = Uri.parse('$baseUrl/rest/v1/user_roles').replace(
      queryParameters: {
        'user_id': 'eq.$userId',
        'select': 'role',
        'limit': '1',
      },
    );
    http.Response response;
    try {
      response = await _httpClient
          .get(uri, headers: _baseHeaders(bearerToken: accessToken))
          .timeout(timeout);
    } on TimeoutException {
      throw const AuthOfflineException('Request timed out');
    } on http.ClientException catch (error) {
      throw AuthOfflineException(error.message);
    }
    if (response.statusCode != 200) {
      return false;
    }
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) {
        return false;
      }
      return decoded.any((item) => item is Map && item['role'] == 'admin');
    } on FormatException {
      return false;
    }
  }

  Future<void> signOut(AuthSession? current) async {
    if (current != null && current.accessToken.isNotEmpty) {
      try {
        final uri = Uri.parse('$baseUrl/auth/v1/logout');
        await _httpClient
            .post(uri, headers: _baseHeaders(bearerToken: current.accessToken))
            .timeout(timeout);
      } catch (_) {
        // Best-effort remote sign-out; local session is always cleared.
      }
    }
    await sessionStore.clear();
  }

  Future<AuthSession> _sessionFromTokenResponse(
    Map<String, dynamic> json, {
    String fallbackUserId = '',
    String fallbackEmail = '',
    String fallbackDisplayName = '',
  }) async {
    final accessToken = json['access_token'];
    final refreshToken = json['refresh_token'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw const AuthApiException('Authentication response lacked a token.');
    }
    if (refreshToken is! String || refreshToken.isEmpty) {
      throw const AuthApiException(
        'Authentication response lacked a refresh token.',
      );
    }
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    final rawUser = json['user'];
    var userId = fallbackUserId;
    var email = fallbackEmail;
    var displayName = fallbackDisplayName;

    if (rawUser is Map) {
      final userMap = Map<String, dynamic>.from(rawUser);
      if (userMap['id'] is String && (userMap['id'] as String).isNotEmpty) {
        userId = userMap['id'] as String;
      }
      if (userMap['email'] is String &&
          (userMap['email'] as String).isNotEmpty) {
        email = userMap['email'] as String;
      }
      final rawMeta = userMap['user_metadata'];
      if (rawMeta is Map) {
        final metaName = rawMeta['display_name'];
        if (metaName is String && metaName.trim().isNotEmpty) {
          displayName = metaName.trim();
        }
      }
    }

    if (userId.isEmpty) {
      throw const AuthApiException('Authentication response lacked user ID.');
    }

    final isAdmin = await fetchIsAdmin(
      userId: userId,
      accessToken: accessToken,
    );
    return AuthSession(
      userId: userId,
      email: email,
      displayName: displayName,
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: _clock().toUtc().add(Duration(seconds: expiresIn)),
      isAdmin: isAdmin,
    );
  }

  Future<Map<String, dynamic>> _sendJsonPost(
    Uri uri, {
    required Map<String, Object?> body,
    bool allowEmptyResponse = false,
  }) async {
    http.Response response;
    try {
      response = await _httpClient
          .post(uri, headers: _baseHeaders(), body: jsonEncode(body))
          .timeout(timeout);
    } on TimeoutException {
      throw const AuthOfflineException('Request timed out');
    } on http.ClientException catch (error) {
      throw AuthOfflineException(error.message);
    }

    final text = utf8.decode(response.bodyBytes);
    Object? decoded;
    if (text.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(text);
      } on FormatException {
        decoded = null;
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = _extractErrorMessage(decoded, response.statusCode);
      throw AuthApiException(
        message,
        statusCode: response.statusCode,
        errorCode: _extractErrorCode(decoded),
      );
    }

    if (allowEmptyResponse && text.trim().isEmpty) {
      return <String, dynamic>{};
    }

    if (decoded is! Map) {
      throw const AuthApiException('Invalid response format from auth server.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  String? _extractErrorCode(Object? decoded) {
    if (decoded is Map) {
      final value = decoded['error_code'];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return null;
  }

  String _extractErrorMessage(Object? decoded, int statusCode) {
    if (decoded is Map) {
      for (final key in ['error_description', 'msg', 'message', 'error']) {
        final value = decoded[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    }
    return 'Authentication failed (HTTP $statusCode).';
  }

  void close() => _httpClient.close();
}
