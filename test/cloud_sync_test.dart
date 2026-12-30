import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:recalldeck/main.dart';
import 'package:recalldeck/models.dart';

http.Response _jsonResponse(
  Object payload, {
  int statusCode = 200,
  Map<String, String> headers = const {},
}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(payload)),
    statusCode,
    headers: {'content-type': 'application/json; charset=utf-8', ...headers},
  );
}

class _FakeSupabaseSyncServer {
  final Map<String, Map<String, Map<String, dynamic>>> decksByUser = {};
  final Map<String, Map<String, Map<String, dynamic>>> cardsByUser = {};
  final Map<String, Map<String, Map<String, dynamic>>> logsByUser = {};
  bool offline = false;
  int syncPullCount = 0;

  Map<String, Map<String, dynamic>> _bucket(
    Map<String, Map<String, Map<String, dynamic>>> store,
    String userId,
  ) {
    return store.putIfAbsent(userId, () => <String, Map<String, dynamic>>{});
  }

  String _userFromRequest(http.Request request) {
    final param = request.url.queryParameters['user_id'];
    if (param != null && param.startsWith('eq.')) {
      return param.substring(3);
    }
    final auth = request.headers['Authorization'] ?? '';
    return auth.replaceFirst('Bearer tok_', '');
  }

  Future<http.Response> handle(http.Request request) async {
    if (offline) {
      throw http.ClientException('Simulated offline');
    }
    final path = request.url.path;
    if (path == '/auth/v1/token') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final email = (body['email'] as String?) ?? 'user1@example.com';
      final userId = email.startsWith('user2') ? 'user-2' : 'user-1';
      return _jsonResponse({
        'access_token': 'tok_$userId',
        'refresh_token': 'ref_$userId',
        'expires_in': 3600,
        'user': {
          'id': userId,
          'email': email,
          'user_metadata': {'display_name': userId},
        },
      });
    }
    if (path == '/rest/v1/user_roles') {
      return _jsonResponse(const []);
    }
    if (path == '/rest/v1/catalog_decks') {
      return _jsonResponse(const [
        {
          'slug': 'jlpt-n3-vocab',
          'name': 'JLPT N3 Vocabulary',
          'description': 'Intermediate N3 deck.',
          'level': 'N3',
          'card_count': 1,
          'author_name': 'RecallDeck',
          'is_official': true,
          'version': 1,
        },
      ]);
    }
    if (path == '/rest/v1/catalog_cards') {
      return _jsonResponse(const [
        {
          'id': 1,
          'card_key': 'n3_cat_1',
          'term': '経験',
          'reading': 'けいけん',
          'meaning': 'experience',
          'word_class': 'Noun',
          'example': 'いい経験でした。',
          'translation': 'It was a good experience.',
          'position': 1,
        },
      ]);
    }
    if (path == '/rest/v1/user_decks') {
      final userId = _userFromRequest(request);
      final bucket = _bucket(decksByUser, userId);
      if (request.method == 'GET') {
        syncPullCount++;
        return _jsonResponse(bucket.values.toList());
      }
      if (request.method == 'POST') {
        final rows = (jsonDecode(request.body) as List).whereType<Map>().map(
          (e) => Map<String, dynamic>.from(e),
        );
        for (final row in rows) {
          bucket[row['sync_id'] as String] = row;
        }
        return http.Response('', 201);
      }
    }
    if (path == '/rest/v1/user_cards') {
      final userId = _userFromRequest(request);
      final bucket = _bucket(cardsByUser, userId);
      if (request.method == 'GET') {
        return _jsonResponse(bucket.values.toList());
      }
      if (request.method == 'POST') {
        final rows = (jsonDecode(request.body) as List).whereType<Map>().map(
          (e) => Map<String, dynamic>.from(e),
        );
        for (final row in rows) {
          bucket[row['id'] as String] = row;
        }
        return http.Response('', 201);
      }
    }
    if (path == '/rest/v1/user_review_logs') {
      final userId = _userFromRequest(request);
      final bucket = _bucket(logsByUser, userId);
      if (request.method == 'GET') {
        return _jsonResponse(bucket.values.toList());
      }
      if (request.method == 'POST') {
        final rows = (jsonDecode(request.body) as List).whereType<Map>().map(
          (e) => Map<String, dynamic>.from(e),
        );
        for (final row in rows) {
          bucket[row['sync_id'] as String] = row;
        }
        return http.Response('', 201);
      }
      if (request.method == 'DELETE') {
        final cardFilter = request.url.queryParameters['card_id'] ?? '';
        if (cardFilter.startsWith('in.(') && cardFilter.endsWith(')')) {
          final inner = cardFilter.substring(4, cardFilter.length - 1);
          final ids = inner
              .split(',')
              .map((part) => part.trim().replaceAll('"', ''))
              .toSet();
          bucket.removeWhere((_, row) => ids.contains(row['card_id']));
        }
        return http.Response('', 204);
      }
    }
    return _jsonResponse(const [], statusCode: 404);
  }
}

void main() {
  final baseTime = DateTime.utc(2026, 12, 28, 12, 0);

  setUpAll(() {
    sqfliteFfiInit();
  });

  test('formatSyncAgo formats relative sync times cleanly', () {
    expect(
      formatSyncAgo(
        baseTime.subtract(const Duration(seconds: 15)),
        now: baseTime,
      ),
      'Synced just now',
    );
    expect(
      formatSyncAgo(
        baseTime.subtract(const Duration(minutes: 4)),
        now: baseTime,
      ),
      'Synced 4 min ago',
    );
    expect(
      formatSyncAgo(baseTime.subtract(const Duration(hours: 3)), now: baseTime),
      'Synced 3 hr ago',
    );
    expect(
      formatSyncAgo(baseTime.subtract(const Duration(days: 2)), now: baseTime),
      'Synced 2 d ago',
    );
  });

  test(
    'AppDatabase upgrades v2 file DB to v3 and backfills sync columns',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'recalldeck_v2_v3_',
      );
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final dbPath = p.join(tempDir.path, 'legacy_v2.db');

      final v2Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: (db, version) async {
            await db.execute('''
            CREATE TABLE decks (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL UNIQUE,
              slug TEXT UNIQUE,
              created_at INTEGER NOT NULL
            )
          ''');
            await db.execute('''
            CREATE TABLE cards (
              id TEXT PRIMARY KEY,
              deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
              term TEXT NOT NULL,
              reading TEXT NOT NULL,
              meaning TEXT NOT NULL,
              word_class TEXT NOT NULL DEFAULT '',
              example TEXT NOT NULL DEFAULT '',
              translation TEXT NOT NULL DEFAULT '',
              state TEXT NOT NULL DEFAULT 'new',
              due_at INTEGER,
              interval_days INTEGER NOT NULL DEFAULT 0,
              ease_factor REAL NOT NULL DEFAULT 2.5,
              review_count INTEGER NOT NULL DEFAULT 0,
              created_at INTEGER NOT NULL
            )
          ''');
            await db.execute('''
            CREATE TABLE review_logs (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              card_id TEXT NOT NULL REFERENCES cards(id) ON DELETE CASCADE,
              deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
              rating INTEGER NOT NULL,
              duration_ms INTEGER NOT NULL DEFAULT 0,
              reviewed_at INTEGER NOT NULL
            )
          ''');
            await db.execute('''
            CREATE TABLE auth_session (
              id INTEGER PRIMARY KEY CHECK (id = 1),
              user_id TEXT NOT NULL,
              email TEXT NOT NULL,
              display_name TEXT NOT NULL DEFAULT '',
              access_token TEXT NOT NULL,
              refresh_token TEXT NOT NULL,
              expires_at INTEGER NOT NULL,
              is_admin INTEGER NOT NULL DEFAULT 0
            )
          ''');
            final n5Id = await db.insert('decks', {
              'name': 'JLPT N5 Vocabulary',
              'slug': 'jlpt-n5-vocab',
              'created_at': 1000,
            });
            await db.insert('decks', {
              'name': '日常会話',
              'slug': null,
              'created_at': 1001,
            });
            await db.insert('decks', {
              'name': 'Food & Travel',
              'slug': null,
              'created_at': 1002,
            });
            await db.insert('decks', {
              'name': 'My Custom Deck',
              'slug': null,
              'created_at': 1003,
            });
            await db.insert('cards', {
              'id': 'c1',
              'deck_id': n5Id,
              'term': '水',
              'reading': 'みず',
              'meaning': 'water',
              'created_at': 2000,
            });
            await db.insert('review_logs', {
              'card_id': 'c1',
              'deck_id': n5Id,
              'rating': 3,
              'duration_ms': 5000,
              'reviewed_at': 3000,
            });
          },
        ),
      );
      await v2Db.close();

      final v3Db = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      try {
        final decks = await v3Db.query('decks', orderBy: 'id ASC');
        expect(decks.length, 4);
        expect(decks[0]['sync_id'], 'catalog:jlpt-n5-vocab');
        expect(decks[0]['updated_at'], 1000);
        expect(decks[0]['deleted_at'], isNull);
        expect(decks[0]['dirty'], 1);
        expect(decks[1]['sync_id'], 'starter:daily-conversation');
        expect(decks[2]['sync_id'], 'starter:food-and-travel');
        expect(decks[3]['sync_id'], 'deck_4_1003');

        final cards = await v3Db.query('cards');
        expect(cards.length, 1);
        expect(cards.first['updated_at'], 2000);
        expect(cards.first['deleted_at'], isNull);
        expect(cards.first['dirty'], 1);

        final logs = await v3Db.query('review_logs');
        expect(logs.length, 1);
        expect(logs.first['sync_id'], 'log_1_3000');
        expect(logs.first['dirty'], 1);

        final syncStateTable = await v3Db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='sync_state'",
        );
        expect(syncStateTable.length, 1);
      } finally {
        await v3Db.close();
      }
    },
  );

  test('CloudSyncClient handles pagination, chunked upserts, delete quoting, and errors', () async {
    final requests = <http.Request>[];
    final mockClient = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' &&
          request.url.path == '/rest/v1/user_decks') {
        final range = request.headers['Range'] ?? '0-499';
        if (range == '0-499') {
          return _jsonResponse(
            List.generate(
              500,
              (i) => {
                'sync_id': 'd_$i',
                'name': 'Deck $i',
                'slug': null,
                'created_at_ms': i,
                'updated_at_ms': i,
                'deleted_at_ms': null,
              },
            ),
            statusCode: 206,
          );
        }
        return _jsonResponse([
          {
            'sync_id': 'd_500',
            'name': 'Deck 500',
            'slug': null,
            'created_at_ms': 500,
            'updated_at_ms': 500,
            'deleted_at_ms': null,
          },
        ]);
      }
      if (request.method == 'POST' &&
          request.url.path == '/rest/v1/user_decks') {
        expect(request.url.queryParameters['on_conflict'], 'user_id,sync_id');
        expect(
          request.headers['Prefer'],
          'resolution=merge-duplicates,return=minimal',
        );
        return http.Response('', 201);
      }
      if (request.method == 'DELETE' &&
          request.url.path == '/rest/v1/user_review_logs') {
        expect(request.url.queryParameters['card_id'], r'in.("id1","id\"2")');
        return http.Response('', 204);
      }
      return _jsonResponse({'message': 'server failure'}, statusCode: 500);
    });

    final client = CloudSyncClient(
      baseUrl: 'https://example.supabase.co/',
      publishableKey: 'sb_publishable_test',
      httpClient: mockClient,
    );
    final decks = await client.fetchUserDecks(
      accessToken: 'tok_u1',
      userId: 'u1',
    );
    expect(decks.length, 501);
    expect(
      requests.where((r) => r.method == 'GET').map((r) => r.headers['Range']),
      ['0-499', '500-999'],
    );

    await client.upsertUserDecks(
      accessToken: 'tok_u1',
      userId: 'u1',
      decks: List.generate(
        205,
        (i) => SyncDeckRecord(
          syncId: 'd_$i',
          name: 'Deck $i',
          createdAtMs: i,
          updatedAtMs: i,
        ),
      ),
    );
    expect(requests.where((r) => r.method == 'POST').length, 2);

    await client.deleteReviewLogsForCards(
      accessToken: 'tok_u1',
      userId: 'u1',
      cardIds: const ['id1', 'id"2'],
    );

    await expectLater(
      client.fetchUserCards(accessToken: 'tok_u1', userId: 'u1'),
      throwsA(
        isA<CloudSyncApiException>().having(
          (e) => e.statusCode,
          'statusCode',
          500,
        ),
      ),
    );
    client.close();

    final offlineClient = CloudSyncClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test',
      httpClient: MockClient(
        (_) async => throw http.ClientException('No network'),
      ),
    );
    await expectLater(
      offlineClient.fetchUserDecks(accessToken: 'tok', userId: 'u1'),
      throwsA(isA<CloudSyncOfflineException>()),
    );
    offlineClient.close();
  });

  test('2-device CloudSyncService merges decks, SRS, deletes, conflicts, and switches accounts safely', () async {
    final server = _FakeSupabaseSyncServer();
    final mockHttp = MockClient(server.handle);

    var clockA = baseTime;
    var clockB = baseTime.add(const Duration(days: 1));
    final dbA = await AppDatabase.openInMemory(databaseFactoryFfi);
    final dbB = await AppDatabase.openInMemory(databaseFactoryFfi);
    final repoA = RecallRepository(dbA, clock: () => clockA);
    final repoB = RecallRepository(dbB, clock: () => clockB);
    final authA = SupabaseAuthClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test',
      sessionStore: MemoryAuthSessionStore(),
      httpClient: mockHttp,
      clock: () => clockA,
    );
    final authB = SupabaseAuthClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test',
      sessionStore: MemoryAuthSessionStore(),
      httpClient: mockHttp,
      clock: () => clockB,
    );
    final syncClient = CloudSyncClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test',
      httpClient: mockHttp,
    );
    final serviceA = CloudSyncService(
      authClient: authA,
      cloudSyncClient: syncClient,
      repository: repoA,
      clock: () => clockA,
    );
    final serviceB = CloudSyncService(
      authClient: authB,
      cloudSyncClient: syncClient,
      repository: repoB,
      clock: () => clockB,
    );

    try {
      await repoA.seedIfEmpty();
      await repoB.seedIfEmpty();

      // Device A downloads a catalog deck, adds a custom card, reviews card '1', deletes card '2'.
      await repoA.importCatalogDeck(
        const CatalogDeck(
          slug: 'jlpt-n3-vocab',
          name: 'JLPT N3 Vocabulary',
          description: 'Intermediate',
          level: 'N3',
          cardCount: 1,
          sampleCards: [
            BrowserCard(
              id: 'n3_cat_1',
              term: '経験',
              reading: 'けいけん',
              meaning: 'experience',
              dueLabel: 'New',
              dueStatus: CardDueStatus.newCard,
              deckName: 'JLPT N3 Vocabulary',
            ),
          ],
        ),
      );
      await repoA.createCard(
        const BrowserCard(
          id: 'custom_a1',
          term: '風',
          reading: 'かぜ',
          meaning: 'wind',
          dueLabel: 'New',
          dueStatus: CardDueStatus.newCard,
          deckName: 'Custom Deck A',
        ),
      );
      await repoA.recordReview(
        cardId: '1',
        rating: ReviewRating.good,
        durationMs: 12000,
      );
      await repoA.deleteCards({'2'});

      final sessionA = await authA.signIn(
        email: 'user1@example.com',
        password: 'password123',
      );
      final pushResult = await serviceA.syncNow(sessionA);
      expect(pushResult.pushedDecks, 7);
      expect(pushResult.deletedCardLogs, 1);

      // Fresh Device B (clock +1 day ahead) syncs and receives everything without overwriting A's SRS.
      final sessionB = await authB.signIn(
        email: 'user1@example.com',
        password: 'password123',
      );
      await serviceB.syncNow(sessionB);
      var snapB = await repoB.loadSnapshot();
      expect(snapB.decks.any((d) => d.sourceSlug == 'jlpt-n3-vocab'), isTrue);
      expect(snapB.decks.any((d) => d.name == 'Custom Deck A'), isTrue);
      expect(snapB.browserCards.any((c) => c.id == 'custom_a1'), isTrue);
      expect(snapB.browserCards.any((c) => c.id == 'n3_cat_1'), isTrue);
      expect(snapB.browserCards.any((c) => c.id == '2'), isFalse);
      final card1OnB = snapB.browserCards.firstWhere((c) => c.id == '1');
      expect(card1OnB.reviewCount, 15);
      expect(
        snapB
            .allDeckStats
            .activityByRange[ReviewActivityRange.days30]!
            .totalReviews,
        1,
      );

      // Concurrent offline edits: A updates content (newer updated_at), B reviews twice (higher review_count).
      clockA = baseTime.add(const Duration(days: 2, hours: 1));
      await repoA.updateCard(
        card1OnB.copyWith(meaning: 'study; diligent practice'),
      );
      clockB = baseTime.add(const Duration(days: 2));
      await repoB.recordReview(
        cardId: '1',
        rating: ReviewRating.easy,
        durationMs: 8000,
      );
      clockB = baseTime.add(const Duration(days: 2, minutes: 5));
      await repoB.recordReview(
        cardId: '1',
        rating: ReviewRating.good,
        durationMs: 9000,
      );

      await serviceA.syncNow(sessionA);
      await serviceB.syncNow(sessionB);
      await serviceA.syncNow(sessionA);

      final snapA = await repoA.loadSnapshot();
      snapB = await repoB.loadSnapshot();
      final mergedA = snapA.browserCards.firstWhere((c) => c.id == '1');
      final mergedB = snapB.browserCards.firstWhere((c) => c.id == '1');
      expect(mergedA.meaning, 'study; diligent practice');
      expect(mergedB.meaning, 'study; diligent practice');
      expect(mergedA.reviewCount, 17);
      expect(mergedB.reviewCount, 17);

      // Deleting a deck on Device A propagates the tombstone to Device B.
      clockA = baseTime.add(const Duration(days: 2, hours: 2));
      await repoA.deleteDeck('Custom Deck A');
      await serviceA.syncNow(sessionA);
      await serviceB.syncNow(sessionB);
      snapB = await repoB.loadSnapshot();
      expect(snapB.decks.any((d) => d.name == 'Custom Deck A'), isFalse);
      expect(snapB.browserCards.any((c) => c.id == 'custom_a1'), isFalse);

      // Switching Device A to user-2 clears user-1's local data without leaking to user-2.
      final sessionUser2 = await authA.signIn(
        email: 'user2@example.com',
        password: 'password123',
      );
      final switchResult = await serviceA.syncNow(sessionUser2);
      expect(switchResult.switchedAccount, isTrue);
      final user2Snap = await repoA.loadSnapshot();
      expect(user2Snap.decks, isEmpty);
      expect(user2Snap.browserCards, isEmpty);
      expect(switchResult.pushedDecks, 0);
      expect(switchResult.pushedCards, 0);
      expect(server.decksByUser['user-2'] ?? const {}, isEmpty);
      expect(user2Snap.browserCards.any((c) => c.id == 'custom_a1'), isFalse);
      expect(server.cardsByUser['user-2']?.containsKey('custom_a1'), isFalse);
    } finally {
      syncClient.close();
      authA.close();
      authB.close();
      await repoA.close();
      await repoB.close();
    }
  });

  group('Cloud Sync UI flows', () {
    late Database db;
    late RecallRepository repo;

    setUp(() async {
      db = await AppDatabase.openInMemory(databaseFactoryFfi);
      repo = RecallRepository(db, clock: () => baseTime);
    });

    tearDown(() async {
      await repo.close();
    });

    Future<void> pumpUntil(
      WidgetTester tester,
      bool Function() predicate,
    ) async {
      for (var i = 0; i < 80; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        if (predicate()) {
          return;
        }
      }
      throw TestFailure('Timed out waiting for async Cloud Sync UI state.');
    }

    testWidgets('Demo mode toggles offline banner with home_sync_button', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const RecallDeckApp());

      expect(find.byKey(const Key('offline_notice_banner')), findsNothing);
      expect(find.byIcon(Icons.sync), findsOneWidget);

      await tester.tap(find.byKey(const Key('home_sync_button')));
      await tester.pump();

      expect(find.byKey(const Key('offline_notice_banner')), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_outlined), findsNWidgets(2));

      await tester.tap(find.byKey(const Key('home_sync_button')));
      await tester.pump();

      expect(find.byKey(const Key('offline_notice_banner')), findsNothing);
    });

    testWidgets(
      'Sign in auto-syncs, shows CLOUD SYNC card, downloads auto-sync, and recovers from offline',
      (WidgetTester tester) async {
        await tester.runAsync(() => repo.seedIfEmpty());
        final server = _FakeSupabaseSyncServer();
        final mockHttp = MockClient(server.handle);
        final authClient = SupabaseAuthClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          sessionStore: SqliteAuthSessionStore(db),
          httpClient: mockHttp,
          clock: () => baseTime,
        );
        final apiClient = CatalogApiClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          httpClient: mockHttp,
        );
        final syncClient = CloudSyncClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          httpClient: mockHttp,
        );
        addTearDown(() {
          authClient.close();
          apiClient.close();
          syncClient.close();
        });

        await tester.pumpWidget(
          RecallDeckApp(
            repository: repo,
            catalogApiClient: apiClient,
            authClient: authClient,
            cloudSyncClient: syncClient,
          ),
        );
        await pumpUntil(
          tester,
          () => find.text('5 decks · 11 cards').evaluate().isNotEmpty,
        );

        // Guest offline-first state on Home & Sidebar.
        expect(find.byKey(const Key('offline_notice_banner')), findsNothing);
        expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        expect(find.text('Offline · local only'), findsOneWidget);
        await tester.tap(find.byKey(const Key('sidebar_item_decks')));
        await tester.pumpAndSettle();

        // Sign in via Home Account button -> triggers hybrid auto-sync.
        await tester.tap(find.byKey(const Key('home_account_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'user1@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'secret123',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await pumpUntil(
          tester,
          () => find.text('All changes synced').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('account_cloud_sync_section')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('account_sync_now_button')),
          findsOneWidget,
        );
        expect(find.text('5 decks · 11 cards backed up'), findsOneWidget);
        expect(server.syncPullCount, greaterThanOrEqualTo(1));

        // Return to Home: shows online sync icon & synced sidebar footer.
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.sync), findsOneWidget);
        expect(find.byIcon(Icons.person), findsOneWidget);

        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        expect(find.text('Synced just now'), findsOneWidget);
        await tester.tap(find.byKey(const Key('sidebar_item_decks')));
        await tester.pumpAndSettle();

        // Downloading a deck while signed in triggers hybrid auto-sync.
        final pullsBeforeDownload = server.syncPullCount;
        await tester.tap(find.byKey(const Key('home_more_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_menu_download_decks')));
        await pumpUntil(
          tester,
          () => find
              .byKey(const Key('catalog_download_jlpt-n3-vocab'))
              .evaluate()
              .isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('catalog_download_jlpt-n3-vocab')),
        );
        await pumpUntil(
          tester,
          () =>
              server.syncPullCount > pullsBeforeDownload &&
              (server.decksByUser['user-1']?.containsKey(
                    'catalog:jlpt-n3-vocab',
                  ) ??
                  false) &&
              (server.cardsByUser['user-1']?.containsKey('n3_cat_1') ??
                  false) &&
              find
                  .byKey(const Key('catalog_saved_jlpt-n3-vocab'))
                  .evaluate()
                  .isNotEmpty &&
              find.byType(CircularProgressIndicator).evaluate().isEmpty,
        );

        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sidebar_item_decks')));
        await pumpUntil(
          tester,
          () =>
              find.byType(RecallDeckSidebar).evaluate().isEmpty &&
              find.text('6 decks · 12 cards').evaluate().isNotEmpty &&
              find.byType(CircularProgressIndicator).evaluate().isEmpty &&
              find
                  .descendant(
                    of: find.byType(HomePage),
                    matching: find.byIcon(Icons.sync),
                  )
                  .evaluate()
                  .isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(find.text('6 decks · 12 cards'), findsOneWidget);

        // Simulate offline sync failure -> banner appears, then retry online recovers.
        server.offline = true;
        await tester.tap(find.byKey(const Key('home_sync_button')));
        await pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('offline_notice_banner'))
                  .evaluate()
                  .isNotEmpty &&
              find.byType(CircularProgressIndicator).evaluate().isEmpty,
        );
        expect(find.byIcon(Icons.cloud_off_outlined), findsNWidgets(2));

        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        expect(find.text('Offline · saved on device'), findsOneWidget);
        await tester.tap(find.byKey(const Key('sidebar_item_decks')));
        await tester.pumpAndSettle();

        server.offline = false;
        await tester.tap(find.byKey(const Key('home_sync_button')));
        await pumpUntil(
          tester,
          () =>
              find
                  .byKey(const Key('offline_notice_banner'))
                  .evaluate()
                  .isEmpty &&
              find.byType(CircularProgressIndicator).evaluate().isEmpty &&
              find
                  .descendant(
                    of: find.byType(HomePage),
                    matching: find.byIcon(Icons.sync),
                  )
                  .evaluate()
                  .isNotEmpty,
        );
        expect(find.byIcon(Icons.sync), findsOneWidget);
      },
    );
  });
}
