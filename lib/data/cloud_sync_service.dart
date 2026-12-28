import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_session_store.dart';
import 'cloud_sync_models.dart';
import 'recall_repository.dart';
import 'supabase_auth_client.dart';

class CloudSyncOfflineException implements Exception {
  const CloudSyncOfflineException([this.message = 'No internet connection.']);

  final String message;

  @override
  String toString() => 'CloudSyncOfflineException: $message';
}

class CloudSyncApiException implements Exception {
  const CloudSyncApiException(this.message, {this.statusCode});

  final int? statusCode;
  final String message;

  @override
  String toString() => 'CloudSyncApiException($statusCode): $message';
}

class CloudSyncClient {
  CloudSyncClient({
    required String baseUrl,
    required this.publishableKey,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
  }) : baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), ''),
       _httpClient = httpClient ?? http.Client();

  static const int _pageSize = 500;
  static const int _upsertChunkSize = 200;
  static const int _deleteChunkSize = 100;

  final String baseUrl;
  final String publishableKey;
  final http.Client _httpClient;
  final Duration timeout;

  Map<String, String> _headers({
    required String accessToken,
    bool includeJsonContentType = false,
    Map<String, String>? extra,
  }) {
    final headers = <String, String>{
      'apikey': publishableKey,
      'Authorization': 'Bearer $accessToken',
      'Accept': 'application/json',
    };
    if (includeJsonContentType) {
      headers['Content-Type'] = 'application/json';
    }
    if (extra != null) {
      headers.addAll(extra);
    }
    return headers;
  }

  Future<List<SyncDeckRecord>> fetchUserDecks({
    required String accessToken,
    required String userId,
  }) async {
    final rows = await _fetchPaginated(
      table: 'user_decks',
      accessToken: accessToken,
      queryParameters: {
        'user_id': 'eq.$userId',
        'select': 'sync_id,name,slug,created_at_ms,updated_at_ms,deleted_at_ms',
        'order': 'created_at_ms.asc,sync_id.asc',
      },
    );
    return rows.map(SyncDeckRecord.fromRemoteJson).toList();
  }

  Future<List<SyncCardRecord>> fetchUserCards({
    required String accessToken,
    required String userId,
  }) async {
    final rows = await _fetchPaginated(
      table: 'user_cards',
      accessToken: accessToken,
      queryParameters: {
        'user_id': 'eq.$userId',
        'select':
            'id,deck_sync_id,term,reading,meaning,word_class,example,'
            'translation,state,due_at_ms,interval_days,ease_factor,'
            'review_count,created_at_ms,updated_at_ms,deleted_at_ms',
        'order': 'created_at_ms.asc,id.asc',
      },
    );
    return rows.map(SyncCardRecord.fromRemoteJson).toList();
  }

  Future<List<SyncReviewLogRecord>> fetchUserReviewLogs({
    required String accessToken,
    required String userId,
  }) async {
    final rows = await _fetchPaginated(
      table: 'user_review_logs',
      accessToken: accessToken,
      queryParameters: {
        'user_id': 'eq.$userId',
        'select':
            'sync_id,card_id,deck_sync_id,rating,duration_ms,reviewed_at_ms',
        'order': 'reviewed_at_ms.asc,sync_id.asc',
      },
    );
    return rows.map(SyncReviewLogRecord.fromRemoteJson).toList();
  }

  Future<void> upsertUserDecks({
    required String accessToken,
    required String userId,
    required List<SyncDeckRecord> decks,
  }) async {
    if (decks.isEmpty) {
      return;
    }
    await _upsertChunked(
      table: 'user_decks',
      onConflict: 'user_id,sync_id',
      accessToken: accessToken,
      payloads: decks.map((deck) => deck.toRemoteJson(userId)).toList(),
    );
  }

  Future<void> upsertUserCards({
    required String accessToken,
    required String userId,
    required List<SyncCardRecord> cards,
  }) async {
    if (cards.isEmpty) {
      return;
    }
    await _upsertChunked(
      table: 'user_cards',
      onConflict: 'user_id,id',
      accessToken: accessToken,
      payloads: cards.map((card) => card.toRemoteJson(userId)).toList(),
    );
  }

  Future<void> upsertUserReviewLogs({
    required String accessToken,
    required String userId,
    required List<SyncReviewLogRecord> logs,
  }) async {
    if (logs.isEmpty) {
      return;
    }
    await _upsertChunked(
      table: 'user_review_logs',
      onConflict: 'user_id,sync_id',
      accessToken: accessToken,
      payloads: logs.map((log) => log.toRemoteJson(userId)).toList(),
    );
  }

  Future<void> deleteReviewLogsForCards({
    required String accessToken,
    required String userId,
    required List<String> cardIds,
  }) async {
    if (cardIds.isEmpty) {
      return;
    }
    for (var start = 0; start < cardIds.length; start += _deleteChunkSize) {
      final end = (start + _deleteChunkSize < cardIds.length)
          ? start + _deleteChunkSize
          : cardIds.length;
      final chunk = cardIds.sublist(start, end);
      final quotedIds = chunk
          .map((id) => '"${id.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"')
          .join(',');
      final uri = Uri.parse('$baseUrl/rest/v1/user_review_logs').replace(
        queryParameters: {
          'user_id': 'eq.$userId',
          'card_id': 'in.($quotedIds)',
        },
      );
      final response = await _send(
        () => _httpClient.delete(
          uri,
          headers: _headers(accessToken: accessToken),
        ),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw CloudSyncApiException(
          _extractApiError(response),
          statusCode: response.statusCode,
        );
      }
    }
  }

  Future<List<Map<String, dynamic>>> _fetchPaginated({
    required String table,
    required String accessToken,
    required Map<String, String> queryParameters,
  }) async {
    final allRows = <Map<String, dynamic>>[];
    var offset = 0;

    while (true) {
      final uri = Uri.parse('$baseUrl/rest/v1/$table')
          .replace(queryParameters: queryParameters);
      final response = await _send(
        () => _httpClient.get(
          uri,
          headers: _headers(
            accessToken: accessToken,
            extra: {
              'Range-Unit': 'items',
              'Range': '$offset-${offset + _pageSize - 1}',
            },
          ),
        ),
      );
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw CloudSyncApiException(
          _extractApiError(response),
          statusCode: response.statusCode,
        );
      }
      final bodyText = utf8.decode(response.bodyBytes);
      if (bodyText.trim().isEmpty) {
        break;
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(bodyText);
      } on FormatException {
        throw const CloudSyncApiException('Invalid JSON from sync server.');
      }
      if (decoded is! List) {
        throw const CloudSyncApiException(
          'Unexpected response from sync server.',
        );
      }
      final pageRows = decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      allRows.addAll(pageRows);
      if (pageRows.length < _pageSize) {
        break;
      }
      offset += _pageSize;
    }

    return allRows;
  }

  Future<void> _upsertChunked({
    required String table,
    required String onConflict,
    required String accessToken,
    required List<Map<String, Object?>> payloads,
  }) async {
    final uri = Uri.parse('$baseUrl/rest/v1/$table')
        .replace(queryParameters: {'on_conflict': onConflict});
    for (var start = 0; start < payloads.length; start += _upsertChunkSize) {
      final end = (start + _upsertChunkSize < payloads.length)
          ? start + _upsertChunkSize
          : payloads.length;
      final chunk = payloads.sublist(start, end);
      final response = await _send(
        () => _httpClient.post(
          uri,
          headers: _headers(
            accessToken: accessToken,
            includeJsonContentType: true,
            extra: const {
              'Prefer': 'resolution=merge-duplicates,return=minimal',
            },
          ),
          body: jsonEncode(chunk),
        ),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw CloudSyncApiException(
          _extractApiError(response),
          statusCode: response.statusCode,
        );
      }
    }
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(timeout);
    } on TimeoutException {
      throw const CloudSyncOfflineException('Sync request timed out.');
    } on http.ClientException catch (error) {
      throw CloudSyncOfflineException(error.message);
    }
  }

  String _extractApiError(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    if (text.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) {
          for (final key in ['message', 'details', 'hint', 'error']) {
            final value = decoded[key];
            if (value is String && value.trim().isNotEmpty) {
              return value.trim();
            }
          }
        }
      } on FormatException {
        // Fall through to status code message.
      }
    }
    return 'Sync failed (HTTP ${response.statusCode}).';
  }

  void close() => _httpClient.close();
}

class CloudSyncResult {
  const CloudSyncResult({
    required this.session,
    required this.syncedAt,
    required this.pulledDecks,
    required this.pulledCards,
    required this.pulledReviewLogs,
    required this.pushedDecks,
    required this.pushedCards,
    required this.pushedReviewLogs,
    required this.deletedCardLogs,
    required this.switchedAccount,
  });

  final AuthSession session;
  final DateTime syncedAt;
  final int pulledDecks;
  final int pulledCards;
  final int pulledReviewLogs;
  final int pushedDecks;
  final int pushedCards;
  final int pushedReviewLogs;
  final int deletedCardLogs;
  final bool switchedAccount;
}

class CloudSyncService {
  CloudSyncService({
    required this.authClient,
    required this.cloudSyncClient,
    required this.repository,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final SupabaseAuthClient authClient;
  final CloudSyncClient cloudSyncClient;
  final RecallRepository repository;
  final DateTime Function() _clock;

  Future<CloudSyncResult> syncNow(AuthSession session) async {
    final AuthSession validSession;
    try {
      validSession = await authClient.ensureValidSession(session);
    } on AuthOfflineException catch (error) {
      throw CloudSyncOfflineException(error.message);
    } on AuthApiException catch (error) {
      throw CloudSyncApiException(error.message, statusCode: error.statusCode);
    }

    final syncState = await repository.loadSyncState();
    final remoteDecks = await cloudSyncClient.fetchUserDecks(
      accessToken: validSession.accessToken,
      userId: validSession.userId,
    );
    final remoteCards = await cloudSyncClient.fetchUserCards(
      accessToken: validSession.accessToken,
      userId: validSession.userId,
    );
    final remoteLogs = await cloudSyncClient.fetchUserReviewLogs(
      accessToken: validSession.accessToken,
      userId: validSession.userId,
    );

    final switchedAccount =
        syncState.userId != null && syncState.userId != validSession.userId;
    if (switchedAccount) {
      await repository.clearLocalDataForAccountSwitch();
      if (remoteDecks.isEmpty) {
        await repository.seedIfEmpty();
      } else {
        await repository.applyRemoteSnapshot(
          decks: remoteDecks,
          cards: remoteCards,
          reviewLogs: remoteLogs,
        );
      }
    } else {
      await repository.applyRemoteSnapshot(
        decks: remoteDecks,
        cards: remoteCards,
        reviewLogs: remoteLogs,
      );
    }

    final dirty = await repository.loadDirtyBatch();
    await cloudSyncClient.upsertUserDecks(
      accessToken: validSession.accessToken,
      userId: validSession.userId,
      decks: dirty.decks,
    );
    await cloudSyncClient.upsertUserCards(
      accessToken: validSession.accessToken,
      userId: validSession.userId,
      cards: dirty.cards,
    );
    if (dirty.deletedCardIds.isNotEmpty) {
      await cloudSyncClient.deleteReviewLogsForCards(
        accessToken: validSession.accessToken,
        userId: validSession.userId,
        cardIds: dirty.deletedCardIds,
      );
    }
    await cloudSyncClient.upsertUserReviewLogs(
      accessToken: validSession.accessToken,
      userId: validSession.userId,
      logs: dirty.reviewLogs,
    );

    final syncedAt = _clock().toUtc();
    await repository.markSynced(
      decks: dirty.decks,
      cards: dirty.cards,
      reviewLogs: dirty.reviewLogs,
      userId: validSession.userId,
      syncedAt: syncedAt,
    );

    return CloudSyncResult(
      session: validSession,
      syncedAt: syncedAt,
      pulledDecks: remoteDecks.length,
      pulledCards: remoteCards.length,
      pulledReviewLogs: remoteLogs.length,
      pushedDecks: dirty.decks.length,
      pushedCards: dirty.cards.length,
      pushedReviewLogs: dirty.reviewLogs.length,
      deletedCardLogs: dirty.deletedCardIds.length,
      switchedAccount: switchedAccount,
    );
  }
}
