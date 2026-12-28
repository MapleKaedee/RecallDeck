import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';
import 'deck_package.dart';

class CatalogOfflineException implements Exception {
  const CatalogOfflineException([this.message = 'No internet connection.']);

  final String message;

  @override
  String toString() => 'CatalogOfflineException: $message';
}

class CatalogApiException implements Exception {
  const CatalogApiException(this.message, {this.statusCode});

  final int? statusCode;
  final String message;

  @override
  String toString() => 'CatalogApiException($statusCode): $message';
}

class CatalogApiClient {
  CatalogApiClient({
    required String baseUrl,
    required this.publishableKey,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 12),
  }) : baseUrl = baseUrl.trim().replaceFirst(RegExp(r'/+$'), ''),
       _httpClient = httpClient ?? http.Client();

  static const int _pageSize = 500;
  static const int _insertChunkSize = 200;
  static const String _submissionSelect =
      'slug,name,description,level,card_count,author_name,author_id,'
      'is_official,status,rejection_reason,version,created_at,updated_at';

  final String baseUrl;
  final String publishableKey;
  final http.Client _httpClient;
  final Duration timeout;

  Map<String, String> _authHeaders({
    String? accessToken,
    bool includeJsonContentType = false,
  }) {
    final headers = <String, String>{
      'apikey': publishableKey,
      'Accept': 'application/json',
    };
    if (includeJsonContentType) {
      headers['Content-Type'] = 'application/json';
    }
    if (accessToken != null && accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $accessToken';
    } else if (!publishableKey.startsWith('sb_')) {
      headers['Authorization'] = 'Bearer $publishableKey';
    }
    return headers;
  }

  static String generateCommunitySlug(String deckName, {DateTime? now}) {
    final cleaned = deckName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final prefix = cleaned.isEmpty
        ? 'deck'
        : (cleaned.length > 32 ? cleaned.substring(0, 32) : cleaned).replaceAll(
            RegExp(r'-+$'),
            '',
          );
    final timestamp = (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch
        .toRadixString(36);
    return '$prefix-$timestamp';
  }

  Future<List<CatalogDeck>> fetchCatalogDecks() async {
    final uri = Uri.parse('$baseUrl/rest/v1/catalog_decks').replace(
      queryParameters: const {
        'status': 'eq.published',
        'select': 'slug,name,description,level,card_count,author_name,is_official,version',
        'order': 'id.asc',
      },
    );
    final rows = await _getJsonList(uri);
    return rows.map(CatalogDeck.fromJson).toList();
  }

  Future<List<BrowserCard>> fetchDeckCards(
    CatalogDeck deck, {
    String? accessToken,
  }) {
    return _fetchCardsBySlug(
      slug: deck.slug,
      deckName: deck.name,
      accessToken: accessToken,
    );
  }

  Future<List<BrowserCard>> fetchSubmissionCards(
    DeckSubmission submission, {
    required String accessToken,
  }) {
    return _fetchCardsBySlug(
      slug: submission.slug,
      deckName: submission.name,
      accessToken: accessToken,
    );
  }

  Future<List<BrowserCard>> _fetchCardsBySlug({
    required String slug,
    required String deckName,
    String? accessToken,
  }) async {
    final allCards = <BrowserCard>[];
    var offset = 0;

    while (true) {
      final uri = Uri.parse('$baseUrl/rest/v1/catalog_cards').replace(
        queryParameters: {
          'deck_slug': 'eq.$slug',
          'select': 'id,card_key,term,reading,meaning,word_class,example,translation,position',
          'order': 'position.asc,id.asc',
        },
      );
      final rows = await _getJsonList(
        uri,
        accessToken: accessToken,
        extraHeaders: {
          'Range-Unit': 'items',
          'Range': '$offset-${offset + _pageSize - 1}',
        },
        allowPartialContent: true,
      );
      allCards.addAll(
        rows.map((row) => BrowserCard.fromCatalogJson(row, deckName: deckName)),
      );
      if (rows.length < _pageSize) {
        break;
      }
      offset += _pageSize;
    }

    return allCards;
  }

  Future<DeckSubmission> submitDeck({
    required String accessToken,
    required String authorId,
    required String name,
    required String description,
    required String level,
    required String authorName,
    required List<DeckPackageCard> cards,
  }) async {
    final trimmedName = name.trim();
    final trimmedLevel = level.trim();
    final trimmedAuthor = authorName.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Deck title cannot be empty.');
    }
    if (trimmedLevel.isEmpty) {
      throw ArgumentError('Level cannot be empty.');
    }
    if (cards.isEmpty) {
      throw ArgumentError('Cannot submit an empty deck.');
    }

    final slug = generateCommunitySlug(trimmedName);
    final deckUri = Uri.parse('$baseUrl/rest/v1/catalog_decks')
        .replace(queryParameters: const {'select': _submissionSelect});
    final deckResponse = await _sendRequest(
      () => _httpClient.post(
        deckUri,
        headers: {
          ..._authHeaders(
            accessToken: accessToken,
            includeJsonContentType: true,
          ),
          'Prefer': 'return=representation',
        },
        body: jsonEncode({
          'slug': slug,
          'name': trimmedName,
          'description': description.trim(),
          'level': trimmedLevel,
          'card_count': cards.length,
          'author_name': trimmedAuthor.isEmpty ? 'Community' : trimmedAuthor,
          'author_id': authorId,
          'is_official': false,
          'status': 'pending',
          'rejection_reason': '',
        }),
      ),
    );
    final createdRows = _parseJsonListResponse(
      deckResponse,
      acceptedStatuses: const {200, 201},
    );
    if (createdRows.isEmpty) {
      throw const CatalogApiException('Server did not return created deck.');
    }

    try {
      final cardsUri = Uri.parse('$baseUrl/rest/v1/catalog_cards');
      for (var start = 0; start < cards.length; start += _insertChunkSize) {
        final end = (start + _insertChunkSize < cards.length)
            ? start + _insertChunkSize
            : cards.length;
        final payload = <Map<String, Object?>>[
          for (var i = start; i < end; i++)
            {
              'deck_slug': slug,
              'card_key': '${slug}_${i + 1}',
              'term': cards[i].term,
              'reading': cards[i].reading,
              'meaning': cards[i].meaning,
              'word_class': cards[i].wordClass,
              'example': cards[i].example,
              'translation': cards[i].translation,
              'position': i + 1,
            },
        ];
        final cardResp = await _sendRequest(
          () => _httpClient.post(
            cardsUri,
            headers: {
              ..._authHeaders(
                accessToken: accessToken,
                includeJsonContentType: true,
              ),
              'Prefer': 'return=minimal',
            },
            body: jsonEncode(payload),
          ),
        );
        if (cardResp.statusCode != 200 &&
            cardResp.statusCode != 201 &&
            cardResp.statusCode != 204) {
          throw CatalogApiException(
            _extractApiError(cardResp),
            statusCode: cardResp.statusCode,
          );
        }
      }
    } catch (_) {
      try {
        await deleteSubmission(accessToken: accessToken, slug: slug);
      } catch (_) {
        // Best-effort cleanup so failed card inserts do not leave empty decks.
      }
      rethrow;
    }

    return DeckSubmission.fromJson(createdRows.first);
  }

  Future<List<DeckSubmission>> fetchMySubmissions({
    required String accessToken,
    required String authorId,
  }) async {
    final uri = Uri.parse('$baseUrl/rest/v1/catalog_decks').replace(
      queryParameters: {
        'author_id': 'eq.$authorId',
        'select': _submissionSelect,
        'order': 'created_at.desc,id.desc',
      },
    );
    final rows = await _getJsonList(uri, accessToken: accessToken);
    return rows.map(DeckSubmission.fromJson).toList();
  }

  Future<void> deleteSubmission({
    required String accessToken,
    required String slug,
  }) async {
    final uri = Uri.parse('$baseUrl/rest/v1/catalog_decks')
        .replace(queryParameters: {'slug': 'eq.$slug'});
    final response = await _sendRequest(
      () => _httpClient.delete(
        uri,
        headers: _authHeaders(accessToken: accessToken),
      ),
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw CatalogApiException(
        _extractApiError(response),
        statusCode: response.statusCode,
      );
    }
  }

  Future<List<DeckSubmission>> fetchModerationQueue({
    required String accessToken,
    SubmissionStatus? status,
  }) async {
    final query = <String, String>{
      'is_official': 'eq.false',
      'select': _submissionSelect,
      'order': 'created_at.desc,id.desc',
    };
    if (status != null) {
      query['status'] = 'eq.${status.apiValue}';
    }
    final uri = Uri.parse('$baseUrl/rest/v1/catalog_decks')
        .replace(queryParameters: query);
    final rows = await _getJsonList(uri, accessToken: accessToken);
    return rows.map(DeckSubmission.fromJson).toList();
  }

  Future<DeckSubmission> approveSubmission({
    required String accessToken,
    required String slug,
  }) {
    return _patchSubmission(
      accessToken: accessToken,
      slug: slug,
      body: {
        'status': SubmissionStatus.published.apiValue,
        'rejection_reason': '',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  Future<DeckSubmission> declineSubmission({
    required String accessToken,
    required String slug,
    required String reason,
  }) {
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw ArgumentError('Rejection reason cannot be empty.');
    }
    return _patchSubmission(
      accessToken: accessToken,
      slug: slug,
      body: {
        'status': SubmissionStatus.rejected.apiValue,
        'rejection_reason': trimmedReason,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  Future<DeckSubmission> _patchSubmission({
    required String accessToken,
    required String slug,
    required Map<String, Object?> body,
  }) async {
    final uri = Uri.parse('$baseUrl/rest/v1/catalog_decks').replace(
      queryParameters: {'slug': 'eq.$slug', 'select': _submissionSelect},
    );
    final response = await _sendRequest(
      () => _httpClient.patch(
        uri,
        headers: {
          ..._authHeaders(
            accessToken: accessToken,
            includeJsonContentType: true,
          ),
          'Prefer': 'return=representation',
        },
        body: jsonEncode(body),
      ),
    );
    final rows = _parseJsonListResponse(
      response,
      acceptedStatuses: const {200},
    );
    if (rows.isEmpty) {
      throw const CatalogApiException('Submission not found or access denied.');
    }
    return DeckSubmission.fromJson(rows.first);
  }

  Future<List<Map<String, dynamic>>> _getJsonList(
    Uri uri, {
    String? accessToken,
    Map<String, String>? extraHeaders,
    bool allowPartialContent = false,
  }) async {
    final headers = <String, String>{
      ..._authHeaders(accessToken: accessToken),
      ...?extraHeaders,
    };
    final response = await _sendRequest(
      () => _httpClient.get(uri, headers: headers),
    );
    return _parseJsonListResponse(
      response,
      acceptedStatuses: allowPartialContent ? const {200, 206} : const {200},
    );
  }

  Future<http.Response> _sendRequest(
    Future<http.Response> Function() execute,
  ) async {
    try {
      return await execute().timeout(timeout);
    } on TimeoutException {
      throw const CatalogOfflineException('Request timed out');
    } on http.ClientException catch (error) {
      throw CatalogOfflineException(error.message);
    }
  }

  List<Map<String, dynamic>> _parseJsonListResponse(
    http.Response response, {
    required Set<int> acceptedStatuses,
  }) {
    if (!acceptedStatuses.contains(response.statusCode)) {
      throw CatalogApiException(
        _extractApiError(response),
        statusCode: response.statusCode,
      );
    }
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! List) {
        throw const FormatException('Expected a JSON list.');
      }
      return decoded.map((item) {
        if (item is! Map) {
          throw const FormatException('Expected a JSON object item.');
        }
        return Map<String, dynamic>.from(item);
      }).toList();
    } on FormatException {
      throw const CatalogApiException(
        'Invalid response format from catalog server.',
      );
    }
  }

  String _extractApiError(http.Response response) {
    try {
      final text = utf8.decode(response.bodyBytes);
      if (text.trim().isNotEmpty) {
        final decoded = jsonDecode(text);
        if (decoded is Map) {
          final msg = decoded['message'] ?? decoded['error'] ?? decoded['hint'];
          if (msg is String && msg.trim().isNotEmpty) {
            return msg.trim();
          }
        }
      }
    } on FormatException {
      // Fall through to status code message.
    }
    return 'Catalog server returned HTTP ${response.statusCode}.';
  }

  void close() => _httpClient.close();
}
