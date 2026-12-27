import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/demo_data.dart';
import 'package:recalldeck/main.dart';

void main() {
  test('totalDueToday sums new, learn, and due counts for demoDecks', () {
    expect(totalDueToday(demoDecks), 100);
  });

  test('dueTodaySummary handles singular, plural, and thousands', () {
    expect(dueTodaySummary(1), '1 card due today');
    expect(dueTodaySummary(100), '100 cards due today');
    expect(dueTodaySummary(1200), '1,200 cards due today');
  });

  Color? itemBackground(WidgetTester tester, String keyName) {
    return tester.widget<Material>(find.byKey(Key(keyName))).color;
  }

  testWidgets(
    '03 Sidebar – Decks opens with Deck List active and closes on tap',
    (WidgetTester tester) async {
      await tester.pumpWidget(const RecallDeckApp());

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      expect(find.byType(RecallDeckSidebar), findsOneWidget);
      expect(find.byType(RecallDeckLogo), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(RecallDeckSidebar),
          matching: find.text('RecallDeck'),
        ),
        findsOneWidget,
      );
      expect(find.text('100 cards due today'), findsOneWidget);
      expect(find.text('Deck List'), findsOneWidget);
      expect(find.text('Card Browser'), findsOneWidget);
      expect(find.text('Statistics'), findsOneWidget);
      expect(find.text('Download Decks'), findsOneWidget);
      expect(find.text('Stored locally · Offline ready'), findsOneWidget);

      expect(
        itemBackground(tester, 'sidebar_item_decks'),
        const Color(0xFFDDE5F3),
      );
      expect(
        itemBackground(tester, 'sidebar_item_card_browser'),
        Colors.transparent,
      );
      expect(
        itemBackground(tester, 'sidebar_item_statistics'),
        Colors.transparent,
      );
      expect(
        itemBackground(tester, 'sidebar_item_download_decks'),
        Colors.transparent,
      );

      await tester.tap(find.byKey(const Key('sidebar_item_decks')));
      await tester.pumpAndSettle();

      expect(find.byType(RecallDeckSidebar), findsNothing);
      expect(find.text('5 decks · 1,800 cards'), findsOneWidget);
    },
  );

  testWidgets(
    '03 Sidebar – Card Browser highlights active item after navigating',
    (WidgetTester tester) async {
      await tester.pumpWidget(const RecallDeckApp());

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('sidebar_item_card_browser')));
      await tester.pumpAndSettle();

      expect(find.byType(RecallDeckSidebar), findsNothing);
      expect(find.text('All decks'), findsOneWidget);
      expect(find.text('11 cards'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      expect(
        itemBackground(tester, 'sidebar_item_card_browser'),
        const Color(0xFFDDE5F3),
      );
      expect(itemBackground(tester, 'sidebar_item_decks'), Colors.transparent);
      expect(
        itemBackground(tester, 'sidebar_item_statistics'),
        Colors.transparent,
      );
    },
  );

  testWidgets(
    '03 Sidebar – Statistics highlights active item and returns to Decks',
    (WidgetTester tester) async {
      await tester.pumpWidget(const RecallDeckApp());

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('sidebar_item_statistics')));
      await tester.pumpAndSettle();

      expect(find.byType(RecallDeckSidebar), findsNothing);
      expect(find.text('All decks'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Statistics'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      expect(
        itemBackground(tester, 'sidebar_item_statistics'),
        const Color(0xFFDDE5F3),
      );
      expect(itemBackground(tester, 'sidebar_item_decks'), Colors.transparent);
      expect(
        itemBackground(tester, 'sidebar_item_card_browser'),
        Colors.transparent,
      );

      await tester.tap(find.byKey(const Key('sidebar_item_decks')));
      await tester.pumpAndSettle();

      expect(find.byType(RecallDeckSidebar), findsNothing);
      expect(find.text('5 decks · 1,800 cards'), findsOneWidget);
    },
  );

  testWidgets(
    '03 Sidebar – Download Decks highlights active item after navigating',
    (WidgetTester tester) async {
      await tester.pumpWidget(const RecallDeckApp());

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('sidebar_item_download_decks')));
      await tester.pumpAndSettle();

      expect(find.byType(RecallDeckSidebar), findsNothing);
      expect(find.text('Download decks'), findsOneWidget);
      expect(find.text('6 decks available'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      expect(
        itemBackground(tester, 'sidebar_item_download_decks'),
        const Color(0xFFDDE5F3),
      );
      expect(itemBackground(tester, 'sidebar_item_decks'), Colors.transparent);
      expect(
        itemBackground(tester, 'sidebar_item_card_browser'),
        Colors.transparent,
      );
      expect(
        itemBackground(tester, 'sidebar_item_statistics'),
        Colors.transparent,
      );
    },
  );
}
