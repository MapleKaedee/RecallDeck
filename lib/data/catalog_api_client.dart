import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';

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

  final String baseUrl;
  final String publishableKey;
  final http.Client _httpClient;
  final Duration timeout;

  Map<String, String> get _baseHeaders {
    final headers = <String, String>{
      'apikey': publishableKey,
      'Accept': 'application/json',
    };
    if (!publishableKey.startsWith('sb_')) {
      headers['Authorization'] = 'Bearer $publishableKey';
    }
    return headers;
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

  Future<List<BrowserCard>> fetchDeckCards(CatalogDeck deck) async {
    final allCards = <BrowserCard>[];
    var offset = 0;

    while (true) {
      final uri = Uri.parse('$baseUrl/rest/v1/catalog_cards').replace(
        queryParameters: {
          'deck_slug': 'eq.${deck.slug}',
          'select': 'id,card_key,term,reading,meaning,word_class,example,translation,position',
          'order': 'position.asc,id.asc',
        },
      );
      final rows = await _getJsonList(
        uri,
        extraHeaders: {
          'Range-Unit': 'items',
          'Range': '$offset-${offset + _pageSize - 1}',
        },
        allowPartialContent: true,
      );
      allCards.addAll(
        rows.map(
          (row) => BrowserCard.fromCatalogJson(row, deckName: deck.name),
        ),
      );
      if (rows.length < _pageSize) {
        break;
      }
      offset += _pageSize;
    }

    return allCards;
  }

  Future<List<Map<String, dynamic>>> _getJsonList(
    Uri uri, {
    Map<String, String>? extraHeaders,
    bool allowPartialContent = false,
  }) async {
    final headers = <String, String>{..._baseHeaders, ...?extraHeaders};
    http.Response response;
    try {
      response = await _httpClient.get(uri, headers: headers).timeout(timeout);
    } on TimeoutException {
      throw const CatalogOfflineException('Request timed out');
    } on http.ClientException catch (error) {
      throw CatalogOfflineException(error.message);
    }

    final ok =
        response.statusCode == 200 ||
        (allowPartialContent && response.statusCode == 206);
    if (!ok) {
      throw CatalogApiException(
        'Catalog server returned HTTP ${response.statusCode}.',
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

  void close() => _httpClient.close();
}
