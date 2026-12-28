import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:recalldeck/main.dart';
import 'package:recalldeck/models.dart';

http.Response _jsonResponse(Object payload, {int statusCode = 200}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(payload)),
    statusCode,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

const _sampleDecksJson = <Map<String, Object?>>[
  {
    'slug': 'jlpt-n5-vocab',
    'name': 'JLPT N5 Vocabulary',
    'description': 'Essential beginner vocabulary for JLPT N5.',
    'level': 'N5',
    'card_count': 10,
    'author_name': 'RecallDeck',
    'is_official': true,
    'version': 1,
  },
  {
    'slug': 'jlpt-n3-vocab',
    'name': 'JLPT N3 Vocabulary',
    'description': 'Core intermediate vocabulary for JLPT N3.',
    'level': 'N3',
    'card_count': 2,
    'author_name': 'RecallDeck',
    'is_official': true,
    'version': 2,
  },
  {
    'slug': 'jlpt-n2-vocab',
    'name': 'JLPT N2 Vocabulary',
    'description': 'Upper-intermediate vocabulary for JLPT N2.',
    'level': 'N2',
    'card_count': 10,
    'author_name': 'Community Author',
    'is_official': false,
    'version': 1,
  },
];

const _sampleN3CardsJson = <Map<String, Object?>>[
  {
    'id': 21,
    'card_key': 'n3_1',
    'term': '経験',
    'reading': 'けいけん',
    'meaning': 'experience',
    'word_class': 'Noun · suru verb',
    'example': 'いい経験になりました。',
    'translation': 'It was a good experience.',
    'position': 1,
  },
  {
    'id': 22,
    'card_key': 'n3_2',
    'term': '準備',
    'reading': 'じゅんび',
    'meaning': 'preparation',
    'word_class': 'Noun · suru verb',
    'example': '旅行の準備をします。',
    'translation': 'I prepare for the trip.',
    'position': 2,
  },
];

void main() {
  final fixedNow = DateTime(2026, 12, 28, 9, 0);

  setUpAll(() {
    sqfliteFfiInit();
  });

  late Database db;
  late RecallRepository repo;

  setUp(() async {
    db = await AppDatabase.openInMemory(databaseFactoryFfi);
    repo = RecallRepository(db, clock: () => fixedNow);
  });

  tearDown(() async {
    await repo.close();
  });

  Future<void> pumpUntil(WidgetTester tester, bool Function() predicate) async {
    for (var i = 0; i < 60; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (predicate()) {
        return;
      }
    }
    throw TestFailure('Timed out waiting for async catalog state.');
  }

  test(
    'fetchCatalogDecks queries published decks with publishable headers',
    () async {
      late http.Request capturedRequest;
      final mockClient = MockClient((request) async {
        capturedRequest = request;
        return _jsonResponse(_sampleDecksJson);
      });
      final client = CatalogApiClient(
        baseUrl: 'https://example.supabase.co/',
        publishableKey: 'sb_publishable_test_key',
        httpClient: mockClient,
      );

      final decks = await client.fetchCatalogDecks();

      expect(capturedRequest.url.path, '/rest/v1/catalog_decks');
      expect(capturedRequest.url.queryParameters['status'], 'eq.published');
      expect(capturedRequest.headers['apikey'], 'sb_publishable_test_key');
      expect(capturedRequest.headers.containsKey('Authorization'), isFalse);

      expect(decks.length, 3);
      expect(decks[1].slug, 'jlpt-n3-vocab');
      expect(decks[1].name, 'JLPT N3 Vocabulary');
      expect(decks[1].level, 'N3');
      expect(decks[1].cardCount, 2);
      expect(decks[1].authorName, 'RecallDeck');
      expect(decks[1].isOfficial, isTrue);
      expect(decks[1].version, 2);

      expect(decks[2].authorName, 'Community Author');
      expect(decks[2].isOfficial, isFalse);

      client.close();
    },
  );

  test('fetchDeckCards queries deck slug and maps catalog fields', () async {
    late http.Request capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return _jsonResponse(_sampleN3CardsJson);
    });
    final client = CatalogApiClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test_key',
      httpClient: mockClient,
    );
    const deck = CatalogDeck(
      slug: 'jlpt-n3-vocab',
      name: 'JLPT N3 Vocabulary',
      description: 'Core intermediate vocabulary for JLPT N3.',
      level: 'N3',
      cardCount: 2,
    );

    final cards = await client.fetchDeckCards(deck);

    expect(capturedRequest.url.path, '/rest/v1/catalog_cards');
    expect(
      capturedRequest.url.queryParameters['deck_slug'],
      'eq.jlpt-n3-vocab',
    );
    expect(capturedRequest.url.queryParameters['order'], 'position.asc,id.asc');

    expect(cards.length, 2);
    expect(cards[0].id, 'n3_1');
    expect(cards[0].term, '経験');
    expect(cards[0].reading, 'けいけん');
    expect(cards[0].meaning, 'experience');
    expect(cards[0].wordClass, 'Noun · suru verb');
    expect(cards[0].example, 'いい経験になりました。');
    expect(cards[0].translation, 'It was a good experience.');
    expect(cards[0].deckName, 'JLPT N3 Vocabulary');
    expect(cards[0].dueStatus, CardDueStatus.newCard);
    expect(cards[0].dueLabel, 'New');

    client.close();
  });

  test('CatalogApiClient maps network, timeout, and HTTP errors', () async {
    final offlineClient = CatalogApiClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test_key',
      httpClient: MockClient(
        (_) async => throw http.ClientException('Connection refused'),
      ),
    );
    await expectLater(
      offlineClient.fetchCatalogDecks(),
      throwsA(isA<CatalogOfflineException>()),
    );
    offlineClient.close();

    final timeoutClient = CatalogApiClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test_key',
      timeout: const Duration(milliseconds: 20),
      httpClient: MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return _jsonResponse(const []);
      }),
    );
    await expectLater(
      timeoutClient.fetchCatalogDecks(),
      throwsA(isA<CatalogOfflineException>()),
    );
    timeoutClient.close();

    final serverErrorClient = CatalogApiClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test_key',
      httpClient: MockClient(
        (_) async => _jsonResponse({'error': 'boom'}, statusCode: 500),
      ),
    );
    await expectLater(
      serverErrorClient.fetchCatalogDecks(),
      throwsA(
        isA<CatalogApiException>().having(
          (e) => e.statusCode,
          'statusCode',
          500,
        ),
      ),
    );
    serverErrorClient.close();
  });

  testWidgets('Download Decks loads REST catalog and persists deck to SQLite', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() => repo.seedIfEmpty());

    final apiClient = CatalogApiClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test_key',
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/catalog_decks')) {
          return _jsonResponse(_sampleDecksJson);
        }
        if (request.url.path.endsWith('/catalog_cards')) {
          return _jsonResponse(_sampleN3CardsJson);
        }
        return _jsonResponse(const [], statusCode: 404);
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(
      RecallDeckApp(repository: repo, catalogApiClient: apiClient),
    );
    await pumpUntil(
      tester,
      () => find.text('5 decks · 11 cards').evaluate().isNotEmpty,
    );

    await tester.tap(find.byKey(const Key('home_more_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_menu_download_decks')));
    await pumpUntil(
      tester,
      () => find.text('3 decks available').evaluate().isNotEmpty,
    );

    expect(find.byKey(const Key('catalog_filter_N2')), findsOneWidget);
    expect(
      find.byKey(const Key('catalog_download_jlpt-n3-vocab')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('catalog_download_jlpt-n3-vocab')));
    await pumpUntil(
      tester,
      () => find
          .byKey(const Key('catalog_saved_jlpt-n3-vocab'))
          .evaluate()
          .isNotEmpty,
    );

    // Mount a fresh widget tree backed by the same SQLite database.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      RecallDeckApp(repository: repo, catalogApiClient: apiClient),
    );
    await pumpUntil(
      tester,
      () => find.text('6 decks · 13 cards').evaluate().isNotEmpty,
    );
    expect(find.text('JLPT N3 Vocabulary'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sidebar_item_card_browser')));
    await tester.pumpAndSettle();

    expect(find.text('13 cards'), findsOneWidget);
    expect(find.text('経験'), findsOneWidget);
    expect(find.text('準備'), findsOneWidget);
  });

  testWidgets('Download Decks shows offline state and retries cleanly', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() => repo.seedIfEmpty());

    var failFetch = true;
    final apiClient = CatalogApiClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test_key',
      httpClient: MockClient((request) async {
        if (failFetch) {
          throw http.ClientException('Offline');
        }
        return _jsonResponse(_sampleDecksJson);
      }),
    );
    addTearDown(apiClient.close);

    await tester.pumpWidget(
      RecallDeckApp(repository: repo, catalogApiClient: apiClient),
    );
    await pumpUntil(
      tester,
      () => find.text('5 decks · 11 cards').evaluate().isNotEmpty,
    );

    await tester.tap(find.byKey(const Key('home_more_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_menu_download_decks')));
    await pumpUntil(
      tester,
      () => find.text('No internet connection').evaluate().isNotEmpty,
    );
    expect(find.byKey(const Key('download_offline_banner')), findsOneWidget);

    failFetch = false;
    await tester.tap(find.byKey(const Key('download_retry_button')));
    await pumpUntil(
      tester,
      () => find.text('3 decks available').evaluate().isNotEmpty,
    );
    expect(find.text('No internet connection'), findsNothing);
  });

  testWidgets(
    'mid-download network error shows SnackBar and leaves DB intact',
    (WidgetTester tester) async {
      await tester.runAsync(() => repo.seedIfEmpty());

      final apiClient = CatalogApiClient(
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'sb_publishable_test_key',
        httpClient: MockClient((request) async {
          if (request.url.path.endsWith('/catalog_decks')) {
            return _jsonResponse(_sampleDecksJson);
          }
          throw http.ClientException('Network dropped');
        }),
      );
      addTearDown(apiClient.close);

      await tester.pumpWidget(
        RecallDeckApp(repository: repo, catalogApiClient: apiClient),
      );
      await pumpUntil(
        tester,
        () => find.text('5 decks · 11 cards').evaluate().isNotEmpty,
      );

      await tester.tap(find.byKey(const Key('home_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_menu_download_decks')));
      await pumpUntil(
        tester,
        () => find.text('3 decks available').evaluate().isNotEmpty,
      );

      await tester.tap(find.byKey(const Key('catalog_download_jlpt-n3-vocab')));
      await pumpUntil(
        tester,
        () => find
            .textContaining('Unable to download JLPT N3 Vocabulary')
            .evaluate()
            .isNotEmpty,
      );

      expect(
        find.byKey(const Key('catalog_download_jlpt-n3-vocab')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('catalog_saved_jlpt-n3-vocab')),
        findsNothing,
      );

      final snapshot = await tester.runAsync(() => repo.loadSnapshot());
      expect(snapshot!.decks.length, 5);
      expect(snapshot.browserCards.length, 11);
    },
  );
}
