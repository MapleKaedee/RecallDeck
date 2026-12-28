import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/demo_data.dart';
import 'package:recalldeck/main.dart';

void main() {
  test('homeDueSubtitle handles 0, singular, plural, and thousands', () {
    expect(homeDueSubtitle(0), 'All caught up');
    expect(homeDueSubtitle(1), '1 card due (1 min)');
    expect(homeDueSubtitle(100), '100 cards due (14 min)');
    expect(homeDueSubtitle(1400), '1,400 cards due (200 min)');
  });

  test('catalogDeckCountLabel and filterCatalogDecks behave as expected', () {
    expect(catalogDeckCountLabel(0), '0 decks available');
    expect(catalogDeckCountLabel(1), '1 deck available');
    expect(catalogDeckCountLabel(6), '6 decks available');

    expect(filterCatalogDecks(demoCatalogDecks).length, 6);
    expect(
      filterCatalogDecks(demoCatalogDecks, level: 'N5').map((d) => d.slug),
      ['jlpt-n5-vocab', 'katakana-loanwords'],
    );
    expect(
      filterCatalogDecks(demoCatalogDecks, query: 'HOTEL').map((d) => d.slug),
      ['travel-phrases'],
    );
    expect(
      filterCatalogDecks(
        demoCatalogDecks,
        level: 'N3',
        query: 'reading',
      ).map((d) => d.slug),
      ['jlpt-n3-vocab'],
    );
    expect(filterCatalogDecks(demoCatalogDecks, query: 'zzzz'), isEmpty);
  });

  testWidgets(
    'HomePage shows sync, account, and more menu opening 13 Download Decks',
    (WidgetTester tester) async {
      await tester.pumpWidget(const RecallDeckApp());

      expect(find.byKey(const Key('home_sync_button')), findsOneWidget);
      expect(find.byKey(const Key('home_account_button')), findsOneWidget);
      expect(find.byKey(const Key('home_more_menu')), findsOneWidget);
      expect(find.byIcon(Icons.sync), findsOneWidget);
      expect(find.textContaining("You're offline"), findsNothing);

      await tester.tap(find.byKey(const Key('home_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_menu_download_decks')));
      await tester.pumpAndSettle();

      expect(find.text('Download decks'), findsOneWidget);
      expect(find.text('6 decks available'), findsOneWidget);
    },
  );

  testWidgets('13 Download Decks searches and filters by level chip', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: DownloadDecksPage()));

    expect(find.text('6 decks available'), findsOneWidget);
    expect(
      find.byKey(const Key('catalog_saved_jlpt-n5-vocab')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('catalog_download_jlpt-n3-vocab')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('catalog_filter_N3')));
    await tester.pump();

    expect(find.text('1 deck available'), findsOneWidget);
    expect(find.text('JLPT N3 Vocabulary'), findsOneWidget);
    expect(find.text('Travel Phrases'), findsNothing);

    await tester.tap(find.byKey(const Key('catalog_filter_all')));
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'hotel');
    await tester.pump();

    expect(find.text('1 deck available'), findsOneWidget);
    expect(find.text('Travel Phrases'), findsOneWidget);
    expect(find.text('JLPT N3 Vocabulary'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();

    expect(find.text('6 decks available'), findsOneWidget);
  });

  testWidgets(
    'downloading a deck updates Saved state, Deck List, and Browser',
    (WidgetTester tester) async {
      await tester.pumpWidget(const RecallDeckApp());

      await tester.tap(find.byKey(const Key('home_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('home_menu_download_decks')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('catalog_download_jlpt-n3-vocab')));
      await tester.pump();

      expect(
        find.byKey(const Key('catalog_saved_jlpt-n3-vocab')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('catalog_download_jlpt-n3-vocab')),
        findsNothing,
      );

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sidebar_item_decks')));
      await tester.pumpAndSettle();

      expect(find.text('6 decks · 2,720 cards'), findsOneWidget);
      expect(find.text('JLPT N3 Vocabulary'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sidebar_item_card_browser')));
      await tester.pumpAndSettle();

      expect(find.text('14 cards'), findsOneWidget);
      expect(find.text('経験'), findsOneWidget);
    },
  );

  testWidgets('14 Download Decks – Offline shows notice and retries online', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const RecallDeckApp());

    await tester.tap(find.byKey(const Key('home_more_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_menu_download_decks')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('download_offline_toggle')));
    await tester.pump();

    expect(find.text('Offline'), findsOneWidget);
    expect(find.byKey(const Key('download_offline_banner')), findsOneWidget);
    expect(find.text('No internet connection'), findsOneWidget);
    expect(
      find.text(
        'Your downloaded decks are still saved on this device and ready to '
        'study offline.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('download_retry_button')));
    await tester.pump();

    expect(find.text('6 decks available'), findsOneWidget);
    expect(find.byKey(const Key('download_offline_banner')), findsNothing);
    expect(find.text('No internet connection'), findsNothing);
  });
}
