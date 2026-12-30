import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:recalldeck/demo_data.dart';
import 'package:recalldeck/main.dart';
import 'package:recalldeck/models.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 27, 10, 0);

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
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (predicate()) {
        return;
      }
    }
    throw TestFailure('Timed out waiting for async SQLite state.');
  }

  test('seedIfEmpty populates 5 decks and 11 cards idempotently', () async {
    await repo.seedIfEmpty();
    await repo.seedIfEmpty();

    final snapshot = await repo.loadSnapshot();
    expect(snapshot.decks.length, 5);
    expect(snapshot.browserCards.length, 11);

    final n5 = snapshot.decks.firstWhere((d) => d.name == 'JLPT N5 Vocabulary');
    expect(n5.sourceSlug, 'jlpt-n5-vocab');
    expect(n5.cardCount, 5);
    expect(n5.newCount, 0);
    expect(n5.learnCount, 1);
    expect(n5.dueCount, 2);

    final byId = {for (final c in snapshot.browserCards) c.id: c};
    expect(byId['1']!.dueStatus, CardDueStatus.dueToday);
    expect(byId['1']!.dueLabel, 'Today');
    expect(byId['1']!.wordClass, 'Noun · suru verb');
    expect(byId['2']!.dueStatus, CardDueStatus.scheduled);
    expect(byId['2']!.dueLabel, '3 d');
    expect(byId['5']!.dueStatus, CardDueStatus.learn);
    expect(byId['5']!.dueLabel, 'Learn');
    expect(byId['7']!.dueStatus, CardDueStatus.newCard);
    expect(byId['7']!.dueLabel, 'New');
    expect(byId['10']!.dueLabel, '2 mo');
  });

  test('createCard, updateCard, and deleteCards persist accurately', () async {
    await repo.seedIfEmpty();

    await repo.createCard(
      const BrowserCard(
        id: 'custom_1',
        term: '水',
        reading: 'みず',
        meaning: 'water',
        dueLabel: 'New',
        dueStatus: CardDueStatus.newCard,
        deckName: 'JLPT N5 Vocabulary',
      ),
    );

    var snapshot = await repo.loadSnapshot();
    expect(snapshot.browserCards.length, 12);
    expect(snapshot.browserCards.first.id, 'custom_1');
    expect(
      snapshot.decks.firstWhere((d) => d.name == 'JLPT N5 Vocabulary').newCount,
      1,
    );

    await repo.updateCard(
      snapshot.browserCards.first.copyWith(
        meaning: 'fresh water',
        deckName: 'Food & Travel',
      ),
    );

    snapshot = await repo.loadSnapshot();
    final updated = snapshot.browserCards.firstWhere((c) => c.id == 'custom_1');
    expect(updated.meaning, 'fresh water');
    expect(updated.deckName, 'Food & Travel');
    expect(
      snapshot.decks
          .firstWhere((d) => d.name == 'JLPT N5 Vocabulary')
          .cardCount,
      5,
    );
    expect(
      snapshot.decks.firstWhere((d) => d.name == 'Food & Travel').cardCount,
      1,
    );

    await repo.deleteCards({'custom_1'});
    snapshot = await repo.loadSnapshot();
    expect(snapshot.browserCards.length, 11);
    expect(snapshot.browserCards.any((c) => c.id == 'custom_1'), isFalse);
  });

  test('importCatalogDeck imports deck and sampleCards idempotently', () async {
    await repo.seedIfEmpty();
    final n3 = demoCatalogDecks.firstWhere((d) => d.slug == 'jlpt-n3-vocab');

    await repo.importCatalogDeck(n3);
    await repo.importCatalogDeck(n3);

    final snapshot = await repo.loadSnapshot();
    expect(snapshot.decks.length, 6);
    expect(snapshot.browserCards.length, 14);
    final imported = snapshot.decks.firstWhere(
      (d) => d.sourceSlug == 'jlpt-n3-vocab',
    );
    expect(imported.name, 'JLPT N3 Vocabulary');
    expect(imported.cardCount, 3);
    expect(imported.newCount, 3);
  });

  test(
    'recordReview updates SRS schedule, logs, stats, and study queue',
    () async {
      await repo.seedIfEmpty();

      final againResult = SrsScheduler.schedule(
        currentState: CardState.review,
        intervalDays: 7,
        easeFactor: 2.5,
        rating: ReviewRating.again,
        now: fixedNow,
      );
      expect(againResult.state, CardState.learning);
      expect(againResult.intervalLabel, '< 10 min');

      final queueBefore = await repo.loadStudyQueue('JLPT N5 Vocabulary');
      expect(queueBefore.any((c) => c.id == '1'), isTrue);

      await repo.recordReview(
        cardId: '1',
        rating: ReviewRating.good,
        durationMs: 65000,
      );

      final snapshot = await repo.loadSnapshot();
      expect(snapshot.reviewedToday, 1);
      expect(snapshot.studyMinutesToday, 1);
      expect(snapshot.allDeckStats.recallRatePercent, 100);
      expect(
        snapshot
            .allDeckStats
            .activityByRange[ReviewActivityRange.days30]!
            .totalReviews,
        1,
      );
      final card1 = snapshot.browserCards.firstWhere((c) => c.id == '1');
      expect(card1.reviewCount, 15);
      expect(card1.dueStatus, CardDueStatus.scheduled);

      final queueAfter = await repo.loadStudyQueue('JLPT N5 Vocabulary');
      expect(queueAfter.any((c) => c.id == '1'), isFalse);
    },
  );

  test('deleteCards cascades deletion to review_logs', () async {
    await repo.seedIfEmpty();
    await repo.recordReview(
      cardId: '1',
      rating: ReviewRating.easy,
      durationMs: 12000,
    );

    var logCount = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM review_logs'),
    );
    expect(logCount, 1);

    await repo.deleteCards({'1'});
    logCount = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM review_logs'),
    );
    expect(logCount, 0);
  });

  testWidgets('RecallDeckApp persists downloads and new cards in SQLite', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() => repo.seedIfEmpty());

    await tester.pumpWidget(RecallDeckApp(repository: repo));
    await pumpUntil(
      tester,
      () => find.text('5 decks · 11 cards').evaluate().isNotEmpty,
    );

    await tester.tap(find.byKey(const Key('home_more_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_menu_download_decks')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('catalog_download_jlpt-n3-vocab')));
    await pumpUntil(
      tester,
      () => find
          .byKey(const Key('catalog_saved_jlpt-n3-vocab'))
          .evaluate()
          .isNotEmpty,
    );

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sidebar_item_card_browser')));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('card_field_term')), '空');
    await tester.enterText(find.byKey(const Key('card_field_reading')), 'そら');
    await tester.enterText(find.byKey(const Key('card_field_meaning')), 'sky');
    await tester.tap(find.byKey(const Key('card_editor_save')));
    await pumpUntil(
      tester,
      () => find.text('15 cards').evaluate().isNotEmpty,
    );

    // Mount a brand-new widget tree backed by the same SQLite database.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(RecallDeckApp(repository: repo));
    await pumpUntil(
      tester,
      () => find.text('6 decks · 15 cards').evaluate().isNotEmpty,
    );
    expect(find.text('JLPT N3 Vocabulary'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sidebar_item_card_browser')));
    await tester.pumpAndSettle();

    expect(find.text('15 cards'), findsOneWidget);
    expect(find.text('空'), findsOneWidget);
    expect(find.text('経験'), findsOneWidget);
  });

  test('fresh unseeded repository loads empty snapshot', () async {
    final snapshot = await repo.loadSnapshot();
    expect(snapshot.decks, isEmpty);
    expect(snapshot.browserCards, isEmpty);
    expect(snapshot.reviewedToday, 0);
    expect(snapshot.studyMinutesToday, 0);
    expect(snapshot.allDeckStats.totalCards, 0);
    expect(snapshot.allDeckStats.progressRows, isEmpty);
  });

  testWidgets(
    'RecallDeckApp shows empty state on fresh DB, Statistics works, and Download Decks populates it',
    (WidgetTester tester) async {
      await tester.pumpWidget(RecallDeckApp(repository: repo));
      await pumpUntil(
        tester,
        () => find.text('0 decks · 0 cards').evaluate().isNotEmpty,
      );

      expect(find.text('All caught up'), findsOneWidget);
      expect(find.text('No cards studied today yet'), findsOneWidget);
      expect(find.byKey(const Key('home_empty_decks_state')), findsOneWidget);
      expect(find.text('No decks yet'), findsOneWidget);
      expect(
        find.byKey(const Key('home_empty_download_button')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home_empty_import_button')), findsOneWidget);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sidebar_item_statistics')));
      await tester.pumpAndSettle();

      expect(find.text('0 cards'), findsOneWidget);
      expect(find.text('0% learned'), findsOneWidget);
      expect(find.text('No decks yet'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sidebar_item_decks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('home_empty_download_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('catalog_download_jlpt-n5-vocab')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('catalog_saved_jlpt-n5-vocab')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('catalog_download_jlpt-n5-vocab')));
      await pumpUntil(
        tester,
        () => find
            .byKey(const Key('catalog_saved_jlpt-n5-vocab'))
            .evaluate()
            .isNotEmpty,
      );

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sidebar_item_decks')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_empty_decks_state')), findsNothing);
      expect(find.text('JLPT N5 Vocabulary'), findsOneWidget);
    },
  );

  test(
    'createDeck persists empty deck and rejects empty or duplicate names',
    () async {
      final created = await repo.createDeck('  JLPT N2 Grammar  ');
      expect(created.name, 'JLPT N2 Grammar');
      expect(created.cardCount, 0);

      final snapshot = await repo.loadSnapshot();
      expect(snapshot.decks.length, 1);
      expect(snapshot.decks.first.name, 'JLPT N2 Grammar');
      expect(snapshot.decks.first.cardCount, 0);

      await expectLater(
        repo.createDeck('   '),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        repo.createDeck('jlpt n2 grammar'),
        throwsA(isA<StateError>()),
      );
    },
  );

  testWidgets(
    'RecallDeckApp Home FAB expands into pill menu with Download deck, Create deck, and Add card',
    (WidgetTester tester) async {
      await tester.pumpWidget(RecallDeckApp(repository: repo));
      await pumpUntil(
        tester,
        () => find
            .byKey(const Key('home_empty_decks_state'))
            .evaluate()
            .isNotEmpty,
      );

      // Expand FAB speed-dial menu.
      await tester.tap(find.byKey(const Key('home_fab')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_fab')), findsNothing);
      expect(find.byKey(const Key('home_fab_menu')), findsOneWidget);
      expect(find.byKey(const Key('home_fab_scrim')), findsOneWidget);
      expect(find.byKey(const Key('home_fab_download_deck')), findsOneWidget);
      expect(find.byKey(const Key('home_fab_create_deck')), findsOneWidget);
      expect(find.byKey(const Key('home_fab_add_card')), findsOneWidget);
      expect(find.text('Download deck'), findsOneWidget);
      expect(find.text('Create deck'), findsOneWidget);
      expect(find.text('Add card'), findsOneWidget);
      expect(find.text('Create filtered deck'), findsNothing);

      // Tap scrim collapses the speed-dial menu back to the + FAB.
      await tester.tap(
        find.byKey(const Key('home_fab_scrim')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home_fab')), findsOneWidget);
      expect(find.byKey(const Key('home_fab_menu')), findsNothing);
      expect(find.byKey(const Key('home_fab_scrim')), findsNothing);

      // Create a new empty deck via speed-dial menu.
      await tester.tap(find.byKey(const Key('home_fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_fab_create_deck')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('create_deck_name_field')),
        'JLPT N2 Grammar',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('create_deck_dialog_confirm')));
      await pumpUntil(
        tester,
        () => find.text('1 deck · 0 cards').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_empty_decks_state')), findsNothing);
      expect(find.text('JLPT N2 Grammar'), findsOneWidget);

      // Remount to verify persistence in SQLite.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(RecallDeckApp(repository: repo));
      await pumpUntil(
        tester,
        () => find.text('1 deck · 0 cards').evaluate().isNotEmpty,
      );
      expect(find.text('JLPT N2 Grammar'), findsOneWidget);

      // Duplicate deck name (case-insensitive) shows inline error and disables confirm.
      await tester.tap(find.byKey(const Key('home_fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_fab_create_deck')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('create_deck_name_field')),
        'jlpt n2 grammar',
      );
      await tester.pump();
      expect(
        find.text('A deck with this name already exists.'),
        findsOneWidget,
      );
      final confirmButton = tester.widget<TextButton>(
        find.byKey(const Key('create_deck_dialog_confirm')),
      );
      expect(confirmButton.onPressed, isNull);
      await tester.tap(find.byKey(const Key('create_deck_dialog_cancel')));
      await tester.pumpAndSettle();

      // Add card option opens CardEditorPage and persists card into SQLite.
      await tester.tap(find.byKey(const Key('home_fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_fab_add_card')));
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorPage), findsOneWidget);
      await tester.enterText(find.byKey(const Key('card_field_term')), '雪');
      await tester.enterText(find.byKey(const Key('card_field_reading')), 'ゆき');
      await tester.enterText(
        find.byKey(const Key('card_field_meaning')),
        'snow',
      );
      await tester.tap(find.byKey(const Key('card_editor_save')));
      await pumpUntil(
        tester,
        () => find.text('1 deck · 1 card').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      // Download deck option navigates to Download decks page.
      await tester.tap(find.byKey(const Key('home_fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_fab_download_deck')));
      await tester.pumpAndSettle();
      expect(find.text('Download decks'), findsOneWidget);
    },
  );

  testWidgets(
    'CardBrowserPage FAB on empty DB still creates card in Default deck',
    (WidgetTester tester) async {
      await tester.pumpWidget(RecallDeckApp(repository: repo));
      await pumpUntil(
        tester,
        () => find
            .byKey(const Key('home_empty_decks_state'))
            .evaluate()
            .isNotEmpty,
      );

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sidebar_item_card_browser')));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('card_field_term')), '水');
      await tester.enterText(find.byKey(const Key('card_field_reading')), 'みず');
      await tester.enterText(
        find.byKey(const Key('card_field_meaning')),
        'water',
      );
      await tester.tap(find.byKey(const Key('card_editor_save')));
      await pumpUntil(
        tester,
        () => find.text('1 card').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sidebar_item_decks')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_empty_decks_state')), findsNothing);
      expect(find.text('1 deck · 1 card'), findsOneWidget);
      expect(find.text('Default'), findsOneWidget);
    },
  );

  test(
    'deleteDeck soft-deletes deck, cascades cards and review_logs, and allows re-creating or re-importing',
    () async {
      await repo.createDeck('Custom Deck');
      await repo.createCard(
        const BrowserCard(
          id: 'cd_1',
          term: '風',
          reading: 'かぜ',
          meaning: 'wind',
          dueLabel: 'New',
          dueStatus: CardDueStatus.newCard,
          deckName: 'Custom Deck',
        ),
      );
      await repo.recordReview(
        cardId: 'cd_1',
        rating: ReviewRating.good,
        durationMs: 5000,
      );

      final n3 = demoCatalogDecks.firstWhere((d) => d.slug == 'jlpt-n3-vocab');
      await repo.importCatalogDeck(n3);

      await repo.deleteDeck('Custom Deck');
      await repo.deleteDeck('JLPT N3 Vocabulary');

      final snapAfterDelete = await repo.loadSnapshot();
      expect(snapAfterDelete.decks, isEmpty);
      expect(snapAfterDelete.browserCards, isEmpty);

      final logCount = Sqflite.firstIntValue(
        await db.rawQuery('SELECT COUNT(*) FROM review_logs'),
      );
      expect(logCount, 0);

      final dirty = await repo.loadDirtyBatch();
      final deletedCustomDeck = dirty.decks.firstWhere(
        (d) => d.name == 'Custom Deck',
      );
      expect(deletedCustomDeck.deletedAtMs, isNotNull);
      final deletedCustomCard = dirty.cards.firstWhere((c) => c.id == 'cd_1');
      expect(deletedCustomCard.deletedAtMs, isNotNull);

      // Re-creating and re-importing soft-deleted decks succeeds cleanly.
      await repo.createDeck('Custom Deck');
      await repo.importCatalogDeck(n3);

      final snapRestored = await repo.loadSnapshot();
      expect(snapRestored.decks.any((d) => d.name == 'Custom Deck'), isTrue);
      expect(
        snapRestored.decks.any((d) => d.sourceSlug == 'jlpt-n3-vocab'),
        isTrue,
      );
      expect(
        snapRestored.browserCards.any((c) => c.deckName == 'JLPT N3 Vocabulary'),
        isTrue,
      );
    },
  );

  testWidgets(
    'Long-pressing a deck opens centered menu with Add card, Export deck, and Delete deck',
    (WidgetTester tester) async {
      await tester.runAsync(() => repo.createDeck('JLPT N2 Grammar'));

      await tester.pumpWidget(RecallDeckApp(repository: repo));
      await pumpUntil(
        tester,
        () => find.text('1 deck · 0 cards').evaluate().isNotEmpty,
      );

      await tester.longPress(find.text('JLPT N2 Grammar'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byKey(const Key('deck_actions_dialog')), findsOneWidget);
      expect(find.byKey(const Key('deck_action_add_card')), findsOneWidget);
      expect(find.byKey(const Key('deck_action_export')), findsOneWidget);
      expect(find.byKey(const Key('deck_action_delete')), findsOneWidget);
      expect(find.text('Add card'), findsOneWidget);
      expect(find.text('Export deck'), findsOneWidget);
      expect(find.text('Delete deck'), findsOneWidget);
      expect(find.text('Study deck'), findsNothing);
      expect(find.text('Publish to catalog'), findsNothing);

      // Add card opens CardEditorPage pre-selected to the held deck.
      await tester.tap(find.byKey(const Key('deck_action_add_card')));
      await tester.pumpAndSettle();
      expect(find.byType(CardEditorPage), findsOneWidget);
      expect(find.text('JLPT N2 Grammar'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('card_field_term')), '雨');
      await tester.enterText(find.byKey(const Key('card_field_reading')), 'あめ');
      await tester.enterText(
        find.byKey(const Key('card_field_meaning')),
        'rain',
      );
      await tester.tap(find.byKey(const Key('card_editor_save')));
      await pumpUntil(
        tester,
        () => find.text('1 deck · 1 card').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      // Long-press -> Delete deck -> Cancel keeps deck intact.
      await tester.longPress(find.text('JLPT N2 Grammar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('deck_action_delete')));
      await tester.pumpAndSettle();
      expect(find.byType(DeleteDeckDialog), findsOneWidget);
      expect(find.text('Delete "JLPT N2 Grammar"?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('delete_deck_dialog_cancel')));
      await tester.pumpAndSettle();
      expect(find.text('1 deck · 1 card'), findsOneWidget);

      // Long-press -> Delete deck -> Confirm deletes deck persistently.
      await tester.longPress(find.text('JLPT N2 Grammar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('deck_action_delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('delete_deck_dialog_confirm')));
      await pumpUntil(
        tester,
        () => find.text('0 decks · 0 cards').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home_empty_decks_state')), findsOneWidget);

      // Remount to confirm deletion persisted in SQLite.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(RecallDeckApp(repository: repo));
      await pumpUntil(
        tester,
        () => find.text('0 decks · 0 cards').evaluate().isNotEmpty,
      );
      expect(find.byKey(const Key('home_empty_decks_state')), findsOneWidget);
      expect(find.text('JLPT N2 Grammar'), findsNothing);
    },
  );
}
