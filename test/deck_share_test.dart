import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:recalldeck/main.dart';
import 'package:recalldeck/models.dart';

class _FakeDeckFileService implements DeckFileService {
  PickedDeckFile? nextPick;
  String? lastSharedFileName;
  Uint8List? lastSharedBytes;
  String? lastSharedSubject;

  @override
  Future<PickedDeckFile?> pickDeckFile() async => nextPick;

  @override
  Future<void> shareDeckFile({
    required String fileName,
    required Uint8List bytes,
    String? subject,
  }) async {
    lastSharedFileName = fileName;
    lastSharedBytes = bytes;
    lastSharedSubject = subject;
  }
}

void main() {
  final fixedNow = DateTime(2026, 12, 28, 10, 0);

  setUpAll(() {
    sqfliteFfiInit();
  });

  group('DeckPackageCodec', () {
    test('round-trips UTF-8 Japanese content with zero SRS fields', () {
      final package = DeckPackage(
        exportedAt: fixedNow.toUtc(),
        deckName: 'JLPT N5 Vocabulary',
        description: 'Essential starter deck.',
        level: 'N5',
        authorName: 'MapleKaedee',
        cards: const [
          DeckPackageCard(
            term: '勉強',
            reading: 'べんきょう',
            meaning: 'study; learning',
            wordClass: 'Noun · suru verb',
            example: '毎日、日本語を勉強します。',
            translation: 'I study Japanese every day.',
          ),
          DeckPackageCard(term: '水', reading: 'みず', meaning: 'water'),
        ],
      );

      final jsonText = DeckPackageCodec.encodeJsonString(package);
      for (final forbiddenKey in [
        'due_at',
        'state',
        'review_count',
        'ease_factor',
        'interval_days',
        'review_logs',
      ]) {
        expect(jsonText, isNot(contains('"$forbiddenKey"')));
      }

      final bytes = DeckPackageCodec.encode(package);
      final decoded = DeckPackageCodec.decodeBytes(bytes);

      expect(decoded.schemaVersion, DeckPackageCodec.currentSchemaVersion);
      expect(decoded.deckName, 'JLPT N5 Vocabulary');
      expect(decoded.description, 'Essential starter deck.');
      expect(decoded.level, 'N5');
      expect(decoded.authorName, 'MapleKaedee');
      expect(decoded.cards.length, 2);
      expect(decoded.cards[0].term, '勉強');
      expect(decoded.cards[0].reading, 'べんきょう');
      expect(decoded.cards[0].wordClass, 'Noun · suru verb');
      expect(decoded.cards[1].term, '水');
      expect(decoded.cards[1].example, '');
    });

    test('rejects invalid files with clear format exceptions', () {
      expect(
        () => DeckPackageCodec.decodeBytes(Uint8List(0)),
        throwsA(isA<DeckPackageFormatException>()),
      );

      final tooLarge = Uint8List(DeckPackageCodec.maxFileBytes + 1);
      expect(
        () => DeckPackageCodec.decodeBytes(tooLarge),
        throwsA(
          isA<DeckPackageFormatException>().having(
            (e) => e.message,
            'message',
            contains('10 MB'),
          ),
        ),
      );

      expect(
        () => DeckPackageCodec.decodeBytes(Uint8List.fromList([0xFF, 0xFE])),
        throwsA(isA<DeckPackageFormatException>()),
      );

      expect(
        () => DeckPackageCodec.decodeJsonString('not json'),
        throwsA(isA<DeckPackageFormatException>()),
      );

      expect(
        () => DeckPackageCodec.decodeJsonString(jsonEncode(['a', 'b'])),
        throwsA(isA<DeckPackageFormatException>()),
      );

      expect(
        () => DeckPackageCodec.decodeJsonString(
          jsonEncode({
            'format': 'other.app',
            'schema_version': 1,
            'deck': {'name': 'Test'},
            'cards': [
              {'term': '水', 'meaning': 'water'},
            ],
          }),
        ),
        throwsA(isA<DeckPackageFormatException>()),
      );

      expect(
        () => DeckPackageCodec.decodeJsonString(
          jsonEncode({
            'format': DeckPackageCodec.formatId,
            'schema_version': 2,
            'deck': {'name': 'Test'},
            'cards': [
              {'term': '水', 'meaning': 'water'},
            ],
          }),
        ),
        throwsA(
          isA<DeckPackageFormatException>().having(
            (e) => e.message,
            'message',
            contains('newer version'),
          ),
        ),
      );

      expect(
        () => DeckPackageCodec.decodeJsonString(
          jsonEncode({
            'format': DeckPackageCodec.formatId,
            'schema_version': 1,
            'deck': {'name': '   '},
            'cards': [
              {'term': '水', 'meaning': 'water'},
            ],
          }),
        ),
        throwsA(isA<DeckPackageFormatException>()),
      );

      expect(
        () => DeckPackageCodec.decodeJsonString(
          jsonEncode({
            'format': DeckPackageCodec.formatId,
            'schema_version': 1,
            'deck': {'name': 'Empty'},
            'cards': const [],
          }),
        ),
        throwsA(isA<DeckPackageFormatException>()),
      );

      expect(
        () => DeckPackageCodec.decodeJsonString(
          jsonEncode({
            'format': DeckPackageCodec.formatId,
            'schema_version': 1,
            'deck': {'name': 'Broken card'},
            'cards': [
              {'term': '', 'meaning': 'water'},
            ],
          }),
        ),
        throwsA(isA<DeckPackageFormatException>()),
      );

      expect(
        () => DeckPackageCodec.decodeJsonString(
          jsonEncode({
            'format': DeckPackageCodec.formatId,
            'schema_version': 1,
            'deck': {'name': 'Broken card'},
            'cards': [
              {'term': '水', 'meaning': '  '},
            ],
          }),
        ),
        throwsA(isA<DeckPackageFormatException>()),
      );
    });

    test('suggestFileName and suggestUniqueDeckName handle edge cases', () {
      expect(
        DeckPackageCodec.suggestFileName('JLPT N5: Vocab / Set?'),
        'jlpt-n5-vocab-set.rdeck',
      );
      expect(DeckPackageCodec.suggestFileName('漢字の基本'), '漢字の基本.rdeck');
      expect(
        DeckPackageCodec.suggestFileName('   ***   '),
        'recalldeck-export.rdeck',
      );

      expect(
        DeckPackageCodec.suggestUniqueDeckName('Travel', ['JLPT N5']),
        'Travel',
      );
      expect(
        DeckPackageCodec.suggestUniqueDeckName('jlpt n5', ['JLPT N5']),
        'jlpt n5 (2)',
      );
      expect(
        DeckPackageCodec.suggestUniqueDeckName('JLPT N5', [
          'JLPT N5',
          'jlpt n5 (2)',
        ]),
        'JLPT N5 (3)',
      );
    });
  });

  group('SQLite & UI deck sharing', () {
    late Database db;
    late RecallRepository repo;

    setUp(() async {
      db = await AppDatabase.openInMemory(databaseFactoryFfi);
      repo = RecallRepository(db, clock: () => fixedNow);
    });

    tearDown(() async {
      await repo.close();
    });

    Future<void> pumpUntil(
      WidgetTester tester,
      bool Function() predicate,
    ) async {
      for (var i = 0; i < 60; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
        if (predicate()) {
          return;
        }
      }
      throw TestFailure('Timed out waiting for async deck share state.');
    }

    test(
      'exportDeckPackage omits SRS state and importDeckPackage resets to New',
      () async {
        await repo.seedIfEmpty();
        await repo.recordReview(
          cardId: '1',
          rating: ReviewRating.easy,
          durationMs: 15000,
        );

        final exported = await repo.exportDeckPackage('JLPT N5 Vocabulary');
        expect(exported.deckName, 'JLPT N5 Vocabulary');
        expect(exported.cards.length, 5);

        final encoded = DeckPackageCodec.encode(exported);
        final jsonText = utf8.decode(encoded);
        expect(jsonText, isNot(contains('"review_count"')));
        expect(jsonText, isNot(contains('"due_at"')));

        // Import into a brand-new deck name.
        await repo.importDeckPackage(
          DeckPackageCodec.decodeBytes(encoded),
          targetDeckName: 'N5 Shared',
        );
        var snapshot = await repo.loadSnapshot();
        expect(snapshot.decks.length, 6);
        final shared = snapshot.decks.firstWhere((d) => d.name == 'N5 Shared');
        expect(shared.sourceSlug, isNull);
        expect(shared.cardCount, 5);
        expect(shared.newCount, 5);
        expect(
          snapshot.browserCards
              .where((c) => c.deckName == 'N5 Shared')
              .every(
                (c) =>
                    c.dueStatus == CardDueStatus.newCard && c.reviewCount == 0,
              ),
          isTrue,
        );

        // Import into an existing deck name merges cards with unique IDs.
        await repo.importDeckPackage(
          DeckPackageCodec.decodeBytes(encoded),
          targetDeckName: 'N5 Shared',
        );
        snapshot = await repo.loadSnapshot();
        expect(
          snapshot.decks.firstWhere((d) => d.name == 'N5 Shared').cardCount,
          10,
        );
      },
    );

    testWidgets('long-press export sends valid .rdeck bytes to share service', (
      WidgetTester tester,
    ) async {
      await tester.runAsync(() => repo.seedIfEmpty());
      final fakeService = _FakeDeckFileService();

      await tester.pumpWidget(
        RecallDeckApp(repository: repo, deckFileService: fakeService),
      );
      await pumpUntil(
        tester,
        () => find.text('5 decks · 11 cards').evaluate().isNotEmpty,
      );

      await tester.longPress(find.text('JLPT N5 Vocabulary'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('deck_action_export')));
      await pumpUntil(tester, () => fakeService.lastSharedBytes != null);

      expect(fakeService.lastSharedFileName, 'jlpt-n5-vocabulary.rdeck');
      expect(fakeService.lastSharedSubject, 'RecallDeck: JLPT N5 Vocabulary');

      final decoded = DeckPackageCodec.decodeBytes(
        fakeService.lastSharedBytes!,
      );
      expect(decoded.deckName, 'JLPT N5 Vocabulary');
      expect(decoded.cards.length, 5);
      expect(decoded.cards.any((c) => c.term == '勉強'), isTrue);
    });

    testWidgets(
      'import flow renames colliding deck, persists to SQLite, and previews cards',
      (WidgetTester tester) async {
        await tester.runAsync(() => repo.seedIfEmpty());
        final sharedPackage = DeckPackage(
          exportedAt: fixedNow.toUtc(),
          deckName: 'JLPT N5 Vocabulary',
          authorName: 'Sensei',
          cards: const [
            DeckPackageCard(term: '空', reading: 'そら', meaning: 'sky'),
            DeckPackageCard(term: '海', reading: 'うみ', meaning: 'ocean'),
          ],
        );
        final fakeService = _FakeDeckFileService()
          ..nextPick = PickedDeckFile(
            name: 'n5-shared.rdeck',
            bytes: DeckPackageCodec.encode(sharedPackage),
          );

        await tester.pumpWidget(
          RecallDeckApp(repository: repo, deckFileService: fakeService),
        );
        await pumpUntil(
          tester,
          () => find.text('5 decks · 11 cards').evaluate().isNotEmpty,
        );

        await tester.tap(find.byKey(const Key('home_more_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_menu_import_deck')));
        await tester.pumpAndSettle();

        expect(find.text('Import deck'), findsOneWidget);
        expect(find.textContaining('By Sensei'), findsOneWidget);
        expect(find.textContaining('renamed to avoid merging'), findsOneWidget);
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('import_deck_name_field')),
              )
              .controller!
              .text,
          'JLPT N5 Vocabulary (2)',
        );

        await tester.enterText(
          find.byKey(const Key('import_deck_name_field')),
          'Imported N5',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('import_dialog_confirm')));
        await pumpUntil(
          tester,
          () => find.text('6 decks · 13 cards').evaluate().isNotEmpty,
        );

        // Verify persistence in a brand-new widget tree.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          RecallDeckApp(repository: repo, deckFileService: fakeService),
        );
        await pumpUntil(
          tester,
          () => find.text('6 decks · 13 cards').evaluate().isNotEmpty,
        );
        expect(find.text('Imported N5'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sidebar_item_card_browser')));
        await tester.pumpAndSettle();

        expect(find.text('13 cards'), findsOneWidget);
        expect(find.text('空'), findsOneWidget);
        expect(find.text('海'), findsOneWidget);
      },
    );

    testWidgets(
      'invalid .rdeck file shows error SnackBar and leaves DB intact',
      (WidgetTester tester) async {
        await tester.runAsync(() => repo.seedIfEmpty());
        final fakeService = _FakeDeckFileService()
          ..nextPick = PickedDeckFile(
            name: 'broken.rdeck',
            bytes: Uint8List.fromList(utf8.encode('{"bad": true}')),
          );

        await tester.pumpWidget(
          RecallDeckApp(repository: repo, deckFileService: fakeService),
        );
        await pumpUntil(
          tester,
          () => find.text('5 decks · 11 cards').evaluate().isNotEmpty,
        );

        await tester.tap(find.byKey(const Key('home_more_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('home_menu_import_deck')));
        await pumpUntil(
          tester,
          () => find
              .text('This file is not a valid RecallDeck (.rdeck) deck.')
              .evaluate()
              .isNotEmpty,
        );

        final snapshot = await tester.runAsync(() => repo.loadSnapshot());
        expect(snapshot!.decks.length, 5);
        expect(snapshot.browserCards.length, 11);
      },
    );
  });
}
