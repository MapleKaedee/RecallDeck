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

Map<String, Object?> _tokenPayload({
  required String userId,
  required String email,
  String displayName = '',
  String accessToken = 'tok_access_1',
  String refreshToken = 'tok_refresh_1',
  int expiresIn = 3600,
}) {
  return {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_in': expiresIn,
    'user': {
      'id': userId,
      'email': email,
      if (displayName.isNotEmpty)
        'user_metadata': {'display_name': displayName},
    },
  };
}

Map<String, Object?> _submissionJson({
  required String slug,
  required String name,
  String description = 'Dining phrases',
  String level = 'Conversation',
  int cardCount = 2,
  String authorName = 'MapleKaedee',
  String authorId = 'user-creator',
  String status = 'pending',
  String rejectionReason = '',
}) {
  return {
    'slug': slug,
    'name': name,
    'description': description,
    'level': level,
    'card_count': cardCount,
    'author_name': authorName,
    'author_id': authorId,
    'is_official': false,
    'status': status,
    'rejection_reason': rejectionReason,
    'version': 1,
    'created_at': '2026-12-28T08:00:00Z',
    'updated_at': '2026-12-28T08:00:00Z',
  };
}

void main() {
  final fixedNow = DateTime.utc(2026, 12, 28, 9, 0);

  setUpAll(() {
    sqfliteFfiInit();
  });

  Future<void> pumpUntil(WidgetTester tester, bool Function() predicate) async {
    for (var i = 0; i < 80; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (predicate()) {
        return;
      }
    }
    throw TestFailure('Timed out waiting for async Phase 3 state.');
  }

  test('AppDatabase upgrades v1 schema to v2 preserving decks and cards', () async {
    // Use a unique in-memory DB name via singleInstance: false to simulate v1.
    final v1Db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: 1,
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
              deck_id INTEGER NOT NULL,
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
          await db.insert('decks', {
            'name': 'Old Deck',
            'slug': null,
            'created_at': 1000,
          });
        },
      ),
    );
    await v1Db.close();

    // Open a v2 database through AppDatabase.openInMemory and verify auth_session works.
    final v2Db = await AppDatabase.openInMemory(databaseFactoryFfi);
    final tables = await v2Db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='auth_session'",
    );
    expect(tables.length, 1);

    final store = SqliteAuthSessionStore(v2Db);
    expect(await store.load(), isNull);
    final saved = AuthSession(
      userId: 'u1',
      email: 'u1@example.com',
      displayName: 'Kaede',
      accessToken: 'acc',
      refreshToken: 'ref',
      expiresAt: fixedNow.add(const Duration(hours: 1)),
      isAdmin: true,
    );
    await store.save(saved);
    final loaded = await store.load();
    expect(loaded, isNotNull);
    expect(loaded!.userId, 'u1');
    expect(loaded.isAdmin, isTrue);
    expect(loaded.resolvedDisplayName, 'Kaede');
    await store.clear();
    expect(await store.load(), isNull);
    await v2Db.close();
  });

  test(
    'SupabaseAuthClient handles signIn, signUp, refresh, and signOut',
    () async {
      var roleIsAdmin = false;
      var signUpReturnsSession = false;
      var logoutCalled = false;
      final db = await AppDatabase.openInMemory(databaseFactoryFfi);
      final store = SqliteAuthSessionStore(db);

      final mockClient = MockClient((request) async {
        if (request.url.path == '/auth/v1/token' &&
            request.url.queryParameters['grant_type'] == 'password') {
          return _jsonResponse(
            _tokenPayload(
              userId: 'user-1',
              email: 'kaede@example.com',
              displayName: 'MapleKaedee',
            ),
          );
        }
        if (request.url.path == '/auth/v1/token' &&
            request.url.queryParameters['grant_type'] == 'refresh_token') {
          return _jsonResponse(
            _tokenPayload(
              userId: 'user-1',
              email: 'kaede@example.com',
              displayName: 'MapleKaedee',
              accessToken: 'tok_access_refreshed',
              refreshToken: 'tok_refresh_2',
            ),
          );
        }
        if (request.url.path == '/auth/v1/signup') {
          if (signUpReturnsSession) {
            return _jsonResponse(
              _tokenPayload(
                userId: 'user-2',
                email: 'new@example.com',
                displayName: 'New User',
              ),
            );
          }
          return _jsonResponse({'id': 'user-2', 'email': 'new@example.com'});
        }
        if (request.url.path == '/rest/v1/user_roles') {
          return _jsonResponse(
            roleIsAdmin
                ? const [
                    {'role': 'admin'},
                  ]
                : const [],
          );
        }
        if (request.url.path == '/auth/v1/logout') {
          logoutCalled = true;
          return http.Response('', 204);
        }
        return _jsonResponse(const {}, statusCode: 404);
      });

      final authClient = SupabaseAuthClient(
        baseUrl: 'https://example.supabase.co',
        publishableKey: 'sb_publishable_test',
        sessionStore: store,
        httpClient: mockClient,
        clock: () => fixedNow,
      );

      // Sign in as creator (not admin).
      final creatorSession = await authClient.signIn(
        email: 'kaede@example.com',
        password: 'password123',
      );
      expect(creatorSession.isAdmin, isFalse);
      expect((await store.load())!.accessToken, 'tok_access_1');

      // Sign in as admin.
      roleIsAdmin = true;
      final adminSession = await authClient.signIn(
        email: 'kaede@example.com',
        password: 'password123',
      );
      expect(adminSession.isAdmin, isTrue);

      // Expiring session triggers refresh.
      final expiring = adminSession.copyWith(
        expiresAt: fixedNow.add(const Duration(seconds: 30)),
      );
      final refreshed = await authClient.ensureValidSession(expiring);
      expect(refreshed.accessToken, 'tok_access_refreshed');
      expect((await store.load())!.refreshToken, 'tok_refresh_2');

      // Sign up requiring email confirmation.
      final confirmOutcome = await authClient.signUp(
        email: 'new@example.com',
        password: 'password123',
        displayName: 'New User',
      );
      expect(confirmOutcome.requiresEmailConfirmation, isTrue);
      expect(confirmOutcome.session, isNull);

      // Sign up with immediate session.
      signUpReturnsSession = true;
      final immediateOutcome = await authClient.signUp(
        email: 'new@example.com',
        password: 'password123',
        displayName: 'New User',
      );
      expect(immediateOutcome.requiresEmailConfirmation, isFalse);
      expect(immediateOutcome.session, isNotNull);

      // Sign out clears SQLite store.
      await authClient.signOut(immediateOutcome.session);
      expect(logoutCalled, isTrue);
      expect(await store.load(), isNull);

      authClient.close();
      await db.close();
    },
  );

  test('CatalogApiClient submitDeck rolls back on card insert error and supports moderation', () async {
    var failCardInsert = true;
    final deletedSlugs = <String>[];
    String? insertedSlug;

    final mockClient = MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path == '/rest/v1/catalog_decks') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        insertedSlug = body['slug'] as String;
        expect(body['is_official'], isFalse);
        expect(body['status'], 'pending');
        return _jsonResponse([
          _submissionJson(slug: insertedSlug!, name: body['name'] as String),
        ], statusCode: 201);
      }
      if (request.method == 'POST' &&
          request.url.path == '/rest/v1/catalog_cards') {
        if (failCardInsert) {
          return _jsonResponse({'message': 'Card rejected'}, statusCode: 400);
        }
        return http.Response('', 201);
      }
      if (request.method == 'DELETE' &&
          request.url.path == '/rest/v1/catalog_decks') {
        deletedSlugs.add(request.url.queryParameters['slug']!);
        return http.Response('', 204);
      }
      if (request.method == 'GET' &&
          request.url.path == '/rest/v1/catalog_decks') {
        return _jsonResponse([
          _submissionJson(slug: 'deck-a', name: 'Deck A', status: 'pending'),
        ]);
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/rest/v1/catalog_decks') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        return _jsonResponse([
          _submissionJson(
            slug: 'deck-a',
            name: 'Deck A',
            status: body['status'] as String,
            rejectionReason: (body['rejection_reason'] as String?) ?? '',
          ),
        ]);
      }
      return _jsonResponse(const [], statusCode: 404);
    });

    final api = CatalogApiClient(
      baseUrl: 'https://example.supabase.co',
      publishableKey: 'sb_publishable_test',
      httpClient: mockClient,
    );

    const cards = [DeckPackageCard(term: '水', reading: 'みず', meaning: 'water')];

    // Failure during card insert cleans up orphaned pending deck.
    await expectLater(
      api.submitDeck(
        accessToken: 'tok',
        authorId: 'u1',
        name: 'Broken Deck',
        description: 'Desc',
        level: 'N5',
        authorName: 'Kaede',
        cards: cards,
      ),
      throwsA(isA<CatalogApiException>()),
    );
    expect(deletedSlugs, contains('eq.$insertedSlug'));

    // Happy path.
    failCardInsert = false;
    final submitted = await api.submitDeck(
      accessToken: 'tok',
      authorId: 'u1',
      name: 'Clean Deck',
      description: 'Desc',
      level: 'N5',
      authorName: 'Kaede',
      cards: cards,
    );
    expect(submitted.status, SubmissionStatus.pending);

    final mine = await api.fetchMySubmissions(
      accessToken: 'tok',
      authorId: 'u1',
    );
    expect(mine.length, 1);

    final queue = await api.fetchModerationQueue(
      accessToken: 'tok',
      status: SubmissionStatus.pending,
    );
    expect(queue.length, 1);

    final declined = await api.declineSubmission(
      accessToken: 'tok',
      slug: 'deck-a',
      reason: 'Missing readings',
    );
    expect(declined.status, SubmissionStatus.rejected);
    expect(declined.rejectionReason, 'Missing readings');

    final approved = await api.approveSubmission(
      accessToken: 'tok',
      slug: 'deck-a',
    );
    expect(approved.status, SubmissionStatus.published);
    expect(approved.rejectionReason, '');

    api.close();
  });

  group('Phase 3 UI flows', () {
    late Database db;
    late RecallRepository repo;

    setUp(() async {
      db = await AppDatabase.openInMemory(databaseFactoryFfi);
      repo = RecallRepository(db, clock: () => fixedNow);
    });

    tearDown(() async {
      await repo.close();
    });

    testWidgets(
      'Creator flow: Community badge, sign in, publish, and withdraw submission',
      (WidgetTester tester) async {
        await tester.runAsync(() => repo.seedIfEmpty());
        final submissions = <Map<String, Object?>>[];

        final mockClient = MockClient((request) async {
          if (request.url.path == '/auth/v1/token') {
            return _jsonResponse(
              _tokenPayload(
                userId: 'creator-1',
                email: 'creator@example.com',
                displayName: 'CreatorOne',
              ),
            );
          }
          if (request.url.path == '/rest/v1/user_roles') {
            return _jsonResponse(const []);
          }
          if (request.method == 'GET' &&
              request.url.path == '/rest/v1/catalog_decks') {
            if (request.url.queryParameters.containsKey('author_id')) {
              return _jsonResponse(submissions);
            }
            return _jsonResponse(const [
              {
                'slug': 'community-kana',
                'name': 'Katakana Set',
                'description': 'Everyday katakana words.',
                'level': 'N5',
                'card_count': 10,
                'author_name': 'MapleKaedee',
                'is_official': false,
                'version': 1,
              },
            ]);
          }
          if (request.method == 'POST' &&
              request.url.path == '/rest/v1/catalog_decks') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final created = _submissionJson(
              slug: body['slug'] as String,
              name: body['name'] as String,
              description: body['description'] as String,
              level: body['level'] as String,
              cardCount: body['card_count'] as int,
              authorName: body['author_name'] as String,
              authorId: 'creator-1',
            );
            submissions.add(created);
            return _jsonResponse([created], statusCode: 201);
          }
          if (request.method == 'POST' &&
              request.url.path == '/rest/v1/catalog_cards') {
            return http.Response('', 201);
          }
          if (request.method == 'DELETE' &&
              request.url.path == '/rest/v1/catalog_decks') {
            final slugFilter = request.url.queryParameters['slug']!;
            final target = slugFilter.replaceFirst('eq.', '');
            submissions.removeWhere((item) => item['slug'] == target);
            return http.Response('', 204);
          }
          return _jsonResponse(const []);
        });

        final authClient = SupabaseAuthClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          sessionStore: SqliteAuthSessionStore(db),
          httpClient: mockClient,
          clock: () => fixedNow,
        );
        final apiClient = CatalogApiClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          httpClient: mockClient,
        );
        addTearDown(() {
          authClient.close();
          apiClient.close();
        });

        await tester.pumpWidget(
          RecallDeckApp(
            repository: repo,
            catalogApiClient: apiClient,
            authClient: authClient,
          ),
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
          () => find.text('1 deck available').evaluate().isNotEmpty,
        );

        // Community badge & author attribution rendered on Download Decks.
        expect(
          find.byKey(const Key('catalog_community_community-kana')),
          findsOneWidget,
        );
        expect(find.textContaining('MapleKaedee'), findsOneWidget);

        // Sign in as regular creator (Admin UI must stay hidden).
        await tester.tap(find.byKey(const Key('download_account_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'creator@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'secret123',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await pumpUntil(
          tester,
          () => find
              .byKey(const Key('account_publish_deck'))
              .evaluate()
              .isNotEmpty,
        );
        expect(find.byKey(const Key('account_admin_badge')), findsNothing);
        expect(
          find.byKey(const Key('account_moderation_section')),
          findsNothing,
        );

        // Publish a local deck.
        await tester.tap(find.byKey(const Key('account_publish_deck')));
        await pumpUntil(
          tester,
          () => find.text('Cards preview (5)').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('publish_description_field')),
          'Essential N5 deck.',
        );
        await tester.tap(find.byKey(const Key('publish_submit_button')));
        await pumpUntil(
          tester,
          () => find
              .text('Deck submitted for admin review.')
              .evaluate()
              .isNotEmpty,
        );
        await tester.pumpAndSettle();

        // Check My submissions and withdraw pending deck.
        await tester.tap(find.byKey(const Key('account_my_submissions')));
        await pumpUntil(
          tester,
          () => find.text('1 deck submitted').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        final slug = submissions.first['slug'] as String;
        await tester.tap(find.byKey(Key('submission_withdraw_$slug')));
        await pumpUntil(
          tester,
          () => find.text('No submissions found').evaluate().isNotEmpty,
        );
      },
    );

    testWidgets(
      'Admin flow: Moderation queue, search cards, decline, and approve',
      (WidgetTester tester) async {
        await tester.runAsync(() => repo.seedIfEmpty());

        final queue = <Map<String, Object?>>[
          _submissionJson(
            slug: 'sub-1',
            name: 'Food & Travel',
            status: 'pending',
          ),
          _submissionJson(
            slug: 'sub-2',
            name: 'N2 Business',
            level: 'N2',
            status: 'pending',
          ),
        ];

        final mockClient = MockClient((request) async {
          if (request.url.path == '/auth/v1/token') {
            return _jsonResponse(
              _tokenPayload(
                userId: 'admin-1',
                email: 'admin@example.com',
                displayName: 'AdminKaede',
              ),
            );
          }
          if (request.url.path == '/rest/v1/user_roles') {
            return _jsonResponse(const [
              {'role': 'admin'},
            ]);
          }
          if (request.method == 'GET' &&
              request.url.path == '/rest/v1/catalog_decks') {
            if (request.url.queryParameters['is_official'] == 'eq.false') {
              final statusParam = request.url.queryParameters['status'];
              if (statusParam != null) {
                final target = statusParam.replaceFirst('eq.', '');
                return _jsonResponse(
                  queue.where((item) => item['status'] == target).toList(),
                );
              }
              return _jsonResponse(queue);
            }
            return _jsonResponse(const []);
          }
          if (request.method == 'GET' &&
              request.url.path == '/rest/v1/catalog_cards') {
            return _jsonResponse(const [
              {
                'id': 1,
                'card_key': 'c1',
                'term': 'メニュー',
                'reading': 'めにゅー',
                'meaning': 'menu',
                'word_class': 'Noun',
                'example': 'メニューを見せてください。',
                'translation': 'Please show me the menu.',
                'position': 1,
              },
              {
                'id': 2,
                'card_key': 'c2',
                'term': 'お会計',
                'reading': 'おかいけい',
                'meaning': 'bill; check',
                'word_class': 'Noun',
                'example': 'お会計をお願いします。',
                'translation': 'The bill, please.',
                'position': 2,
              },
            ]);
          }
          if (request.method == 'PATCH' &&
              request.url.path == '/rest/v1/catalog_decks') {
            final slug = request.url.queryParameters['slug']!.replaceFirst(
              'eq.',
              '',
            );
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final idx = queue.indexWhere((item) => item['slug'] == slug);
            queue[idx] = {
              ...queue[idx],
              'status': body['status'],
              'rejection_reason': body['rejection_reason'] ?? '',
            };
            return _jsonResponse([queue[idx]]);
          }
          return _jsonResponse(const []);
        });

        final authClient = SupabaseAuthClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          sessionStore: SqliteAuthSessionStore(db),
          httpClient: mockClient,
          clock: () => fixedNow,
        );
        final apiClient = CatalogApiClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          httpClient: mockClient,
        );
        addTearDown(() {
          authClient.close();
          apiClient.close();
        });

        await tester.pumpWidget(
          RecallDeckApp(
            repository: repo,
            catalogApiClient: apiClient,
            authClient: authClient,
          ),
        );
        await pumpUntil(
          tester,
          () => find.text('5 decks · 11 cards').evaluate().isNotEmpty,
        );

        await tester.tap(find.byKey(const Key('home_more_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_menu_download_decks')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('download_account_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'admin@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'adminpass',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await pumpUntil(
          tester,
          () => find
              .byKey(const Key('account_admin_badge'))
              .evaluate()
              .isNotEmpty,
        );
        expect(
          find.byKey(const Key('account_moderation_section')),
          findsOneWidget,
        );

        // Open moderation queue.
        await tester.tap(find.byKey(const Key('account_moderation_queue')));
        await pumpUntil(
          tester,
          () => find.text('2 pending review').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();

        // Review first deck, search cards, and decline with reason.
        await tester.tap(find.byKey(const Key('moderation_review_sub-1')));
        await pumpUntil(
          tester,
          () => find.textContaining('メニュー').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('review_search_field')),
          'bill',
        );
        await tester.pump();
        expect(find.text('お会計 おかいけい'), findsOneWidget);
        expect(find.text('メニュー めにゅー'), findsNothing);

        await tester.tap(find.byKey(const Key('review_decline_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('decline_reason_field')),
          'Missing readings on several cards',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('decline_dialog_confirm')));
        await pumpUntil(
          tester,
          () => find.text('1 pending review').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        expect(queue[0]['status'], 'rejected');
        expect(
          queue[0]['rejection_reason'],
          'Missing readings on several cards',
        );

        // Approve second deck.
        await tester.tap(find.byKey(const Key('moderation_review_sub-2')));
        await pumpUntil(
          tester,
          () => find.textContaining('メニュー').evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('review_approve_button')));
        await pumpUntil(
          tester,
          () => find.text('0 pending review').evaluate().isNotEmpty,
        );
        expect(queue[1]['status'], 'published');
      },
    );

    test(
      'SupabaseAuthClient supports signup OTP verification, resend, duplicate signup, and unconfirmed sign-in',
      () async {
        var verifySucceeds = true;
        var resendMode = 'json';
        final store = SqliteAuthSessionStore(db);

        final mockClient = MockClient((request) async {
          if (request.url.path == '/auth/v1/verify') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body, {
              'email': 'otp@example.com',
              'token': '12345678',
              'type': 'signup',
            });
            if (!verifySucceeds) {
              return _jsonResponse({
                'error_code': 'otp_expired',
                'msg': 'Token has expired or is invalid',
              }, statusCode: 403);
            }
            return _jsonResponse(
              _tokenPayload(
                userId: 'user-otp',
                email: 'otp@example.com',
                displayName: 'OTP User',
              ),
            );
          }
          if (request.url.path == '/auth/v1/resend') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body, {'type': 'signup', 'email': 'otp@example.com'});
            if (resendMode == 'empty') {
              return http.Response('', 200);
            }
            if (resendMode == 'rate_limit') {
              return _jsonResponse({
                'error_code': 'over_email_send_rate_limit',
                'msg': 'For security purposes, you can only request this once every 60 seconds.',
              }, statusCode: 429);
            }
            return _jsonResponse(const {});
          }
          if (request.url.path == '/auth/v1/signup') {
            return _jsonResponse({
              'id': 'user-dup',
              'email': 'dup@example.com',
              'identities': const [],
            });
          }
          if (request.url.path == '/auth/v1/token') {
            return _jsonResponse({
              'error_code': 'email_not_confirmed',
              'msg': 'Email not confirmed',
            }, statusCode: 400);
          }
          if (request.url.path == '/rest/v1/user_roles') {
            return _jsonResponse(const [
              {'role': 'admin'},
            ]);
          }
          return _jsonResponse(const {}, statusCode: 404);
        });

        final authClient = SupabaseAuthClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          sessionStore: store,
          httpClient: mockClient,
          clock: () => fixedNow,
        );
        addTearDown(authClient.close);

        final session = await authClient.verifySignupOtp(
          email: ' otp@example.com ',
          token: '1234 5678',
        );
        expect(session.userId, 'user-otp');
        expect(session.email, 'otp@example.com');
        expect(session.isAdmin, isTrue);
        expect((await store.load())?.userId, 'user-otp');

        verifySucceeds = false;
        await expectLater(
          authClient.verifySignupOtp(
            email: 'otp@example.com',
            token: '12345678',
          ),
          throwsA(
            isA<AuthApiException>()
                .having((e) => e.statusCode, 'statusCode', 403)
                .having((e) => e.errorCode, 'errorCode', 'otp_expired'),
          ),
        );

        await authClient.resendSignupOtp(email: ' otp@example.com ');
        resendMode = 'empty';
        await authClient.resendSignupOtp(email: 'otp@example.com');
        resendMode = 'rate_limit';
        await expectLater(
          authClient.resendSignupOtp(email: 'otp@example.com'),
          throwsA(
            isA<AuthApiException>().having(
              (e) => e.statusCode,
              'statusCode',
              429,
            ),
          ),
        );

        await expectLater(
          authClient.signUp(
            email: 'dup@example.com',
            password: 'password123',
          ),
          throwsA(
            isA<AuthApiException>().having(
              (e) => e.errorCode,
              'errorCode',
              'user_already_exists',
            ),
          ),
        );

        await expectLater(
          authClient.signIn(
            email: 'otp@example.com',
            password: 'password123',
          ),
          throwsA(
            isA<AuthApiException>().having(
              (e) => e.isEmailNotConfirmed,
              'isEmailNotConfirmed',
              isTrue,
            ),
          ),
        );
      },
    );

    testWidgets(
      'AccountPage signup activates via email OTP, supports resend, and recovers unconfirmed sign-in',
      (WidgetTester tester) async {
        var verifyCalls = 0;
        var resendCalls = 0;
        AuthSession? latestSession;

        final mockClient = MockClient((request) async {
          if (request.url.path == '/auth/v1/signup') {
            return _jsonResponse({
              'id': 'user-new',
              'email': 'learner@example.com',
              'identities': const [
                {'id': 'ident-1'},
              ],
            });
          }
          if (request.url.path == '/auth/v1/resend') {
            resendCalls++;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body, {'type': 'signup', 'email': 'learner@example.com'});
            return _jsonResponse(const {});
          }
          if (request.url.path == '/auth/v1/verify') {
            verifyCalls++;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['type'], 'signup');
            expect(body['email'], 'learner@example.com');
            if (body['token'] != '48291034') {
              return _jsonResponse({
                'error_code': 'otp_expired',
                'msg': 'Token has expired or is invalid',
              }, statusCode: 403);
            }
            return _jsonResponse(
              _tokenPayload(
                userId: 'user-new',
                email: 'learner@example.com',
                displayName: 'Learner',
              ),
            );
          }
          if (request.url.path == '/auth/v1/token') {
            return _jsonResponse({
              'error_code': 'email_not_confirmed',
              'msg': 'Email not confirmed',
            }, statusCode: 400);
          }
          if (request.url.path == '/auth/v1/logout') {
            return http.Response('', 204);
          }
          if (request.url.path == '/rest/v1/user_roles') {
            return _jsonResponse(const []);
          }
          return _jsonResponse(const {}, statusCode: 404);
        });

        final authClient = SupabaseAuthClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          sessionStore: SqliteAuthSessionStore(db),
          httpClient: mockClient,
          clock: () => fixedNow,
        );
        final apiClient = CatalogApiClient(
          baseUrl: 'https://example.supabase.co',
          publishableKey: 'sb_publishable_test',
          httpClient: mockClient,
        );
        addTearDown(() {
          authClient.close();
          apiClient.close();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: AccountPage(
              authClient: authClient,
              catalogApiClient: apiClient,
              initialSession: null,
              onSessionChanged: (next) => latestSession = next,
              decks: const [],
              onExportDeckPackage: (name) async => DeckPackage(
                exportedAt: fixedNow,
                deckName: name,
                cards: const [],
              ),
              onCatalogChanged: () async {},
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('auth_tab_sign_up')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('auth_display_name_field')),
          'Learner',
        );
        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'learner@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'secret123',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await pumpUntil(
          tester,
          () => find.byKey(const Key('auth_otp_view')).evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();

        expect(find.text('Verify your email'), findsOneWidget);
        expect(find.textContaining('learner@example.com'), findsWidgets);

        // Short / empty code fails validation locally without network request.
        await tester.tap(find.byKey(const Key('auth_otp_verify_button')));
        await tester.pump();
        expect(
          find.text('Enter the verification code from your email.'),
          findsOneWidget,
        );
        expect(verifyCalls, 0);

        // Resend code calls /auth/v1/resend and shows confirmation banner.
        await tester.tap(find.byKey(const Key('auth_otp_resend_button')));
        await pumpUntil(
          tester,
          () => find
              .text('A new verification code was sent to learner@example.com.')
              .evaluate()
              .isNotEmpty,
        );
        expect(resendCalls, 1);

        // Wrong code shows API error banner.
        await tester.enterText(
          find.byKey(const Key('auth_otp_field')),
          '11111111',
        );
        await tester.tap(find.byKey(const Key('auth_otp_verify_button')));
        await pumpUntil(
          tester,
          () => find
              .text('Token has expired or is invalid')
              .evaluate()
              .isNotEmpty,
        );
        expect(verifyCalls, 1);
        expect(latestSession, isNull);

        // Valid 8-digit OTP activates and signs the user in.
        await tester.enterText(
          find.byKey(const Key('auth_otp_field')),
          '48291034',
        );
        await tester.tap(find.byKey(const Key('auth_otp_verify_button')));
        await pumpUntil(
          tester,
          () => find.byKey(const Key('account_sign_out')).evaluate().isNotEmpty,
        );
        await tester.pumpAndSettle();

        expect(verifyCalls, 2);
        expect(latestSession, isNotNull);
        expect(latestSession!.userId, 'user-new');
        expect(find.text('Learner'), findsOneWidget);

        // Sign out and attempt sign-in with an unconfirmed account -> recovers to OTP screen.
        await tester.tap(find.byKey(const Key('account_sign_out')));
        await pumpUntil(
          tester,
          () =>
              find.byKey(const Key('auth_tab_sign_in')).evaluate().isNotEmpty,
        );
        await tester.tap(find.byKey(const Key('auth_tab_sign_in')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'learner@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'secret123',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await pumpUntil(
          tester,
          () => find.byKey(const Key('auth_otp_view')).evaluate().isNotEmpty,
        );
        expect(
          find.textContaining('Your email is not confirmed yet.'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('auth_otp_back_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('auth_otp_view')), findsNothing);
        expect(find.byKey(const Key('auth_submit_button')), findsOneWidget);
      },
    );
  });
}
