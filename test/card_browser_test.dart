import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/demo_data.dart';
import 'package:recalldeck/main.dart';

void main() {
  test('cardCountLabel handles 0, singular, plural, and thousands', () {
    expect(cardCountLabel(0), '0 cards');
    expect(cardCountLabel(1), '1 card');
    expect(cardCountLabel(11), '11 cards');
    expect(cardCountLabel(1800), '1,800 cards');
  });

  test('filterBrowserCards filters by term, reading, meaning, and deck', () {
    expect(filterBrowserCards(demoBrowserCards).length, 11);
    expect(filterBrowserCards(demoBrowserCards, query: '勉強').map((c) => c.id), [
      '1',
    ]);
    expect(
      filterBrowserCards(demoBrowserCards, query: 'べんきょう').map((c) => c.id),
      ['1'],
    );
    expect(
      filterBrowserCards(demoBrowserCards, query: 'SCHOOL').map((c) => c.id),
      ['2'],
    );
    expect(
      filterBrowserCards(
        demoBrowserCards,
        deckName: 'JLPT N5 Vocabulary',
      ).length,
      5,
    );
    expect(
      filterBrowserCards(
        demoBrowserCards,
        deckName: 'JLPT N4 Vocabulary',
        query: 'train',
      ).map((c) => c.id),
      ['7'],
    );
    expect(filterBrowserCards(demoBrowserCards, query: 'zzzzzz'), isEmpty);
  });

  Color? rowBackground(WidgetTester tester, String id) {
    return tester.widget<Material>(find.byKey(Key('card_row_$id'))).color;
  }

  Color? checkboxBackground(WidgetTester tester, String id) {
    final decoration =
        tester
                .widget<Container>(find.byKey(Key('card_checkbox_$id')))
                .decoration
            as BoxDecoration?;
    return decoration?.color;
  }

  EdgeInsets headerPadding(WidgetTester tester) {
    return tester
            .widget<Padding>(
              find.byKey(const Key('card_browser_table_header_padding')),
            )
            .padding
        as EdgeInsets;
  }

  Widget buildBrowser() {
    return const MaterialApp(home: CardBrowserPage());
  }

  testWidgets('07 Card Browser renders header, search, rows, and FAB', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(buildBrowser());

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.backgroundColor, const Color(0xFF1E50A2));
    expect(find.text('All decks'), findsOneWidget);
    expect(find.text('11 cards'), findsOneWidget);
    expect(find.text('Search term, reading or meaning'), findsOneWidget);
    expect(find.byIcon(Icons.checklist), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(headerPadding(tester).left, 16);

    expect(find.text('勉強'), findsOneWidget);
    expect(find.text('Today'), findsWidgets);
    expect(find.text('学校'), findsOneWidget);
    expect(find.text('3 d'), findsOneWidget);
    expect(find.text('食べる'), findsOneWidget);
    expect(find.text('Learn'), findsOneWidget);
    expect(find.byKey(const Key('card_checkbox_1')), findsNothing);
  });

  testWidgets('search filters by reading and meaning and clears cleanly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(buildBrowser());

    await tester.enterText(find.byType(TextField), 'べんきょう');
    await tester.pump();

    expect(find.text('1 card'), findsOneWidget);
    expect(find.text('勉強'), findsOneWidget);
    expect(find.text('学校'), findsNothing);

    await tester.enterText(find.byType(TextField), 'school');
    await tester.pump();

    expect(find.text('1 card'), findsOneWidget);
    expect(find.text('学校'), findsOneWidget);
    expect(find.text('勉強'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();

    expect(find.text('11 cards'), findsOneWidget);
    expect(find.text('勉強'), findsOneWidget);
    expect(find.text('学校'), findsOneWidget);
  });

  testWidgets('deck dropdown filters cards by deck', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(buildBrowser());

    await tester.tap(find.text('All decks'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('JLPT N5 Vocabulary').last);
    await tester.pumpAndSettle();

    expect(find.text('JLPT N5 Vocabulary'), findsOneWidget);
    expect(find.text('5 cards'), findsOneWidget);
    expect(find.text('勉強'), findsOneWidget);
    expect(find.text('電車'), findsNothing);

    await tester.tap(find.text('JLPT N5 Vocabulary'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('All decks').last);
    await tester.pumpAndSettle();

    expect(find.text('All decks'), findsOneWidget);
    expect(find.text('11 cards'), findsOneWidget);
  });

  testWidgets(
    '08 Card Browser – Selected toggles selection via checklist and closes',
    (WidgetTester tester) async {
      await tester.pumpWidget(buildBrowser());

      await tester.tap(find.byIcon(Icons.checklist));
      await tester.pumpAndSettle();

      final selectedAppBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(selectedAppBar.backgroundColor, const Color(0xFF172F66));
      expect(find.text('0 selected'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.byIcon(Icons.delete), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(headerPadding(tester).left, 44);
      expect(find.byKey(const Key('card_checkbox_1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('card_row_2')));
      await tester.tap(find.byKey(const Key('card_row_3')));
      await tester.pump();

      expect(find.text('2 selected'), findsOneWidget);
      expect(rowBackground(tester, '2'), const Color(0xFFDDE5F3));
      expect(rowBackground(tester, '3'), const Color(0xFFDDE5F3));
      expect(rowBackground(tester, '1'), Colors.transparent);
      expect(checkboxBackground(tester, '2'), const Color(0xFF1E50A2));
      expect(checkboxBackground(tester, '3'), const Color(0xFF1E50A2));
      expect(checkboxBackground(tester, '1'), Colors.transparent);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      final normalAppBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(normalAppBar.backgroundColor, const Color(0xFF1E50A2));
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(headerPadding(tester).left, 16);
      expect(find.byKey(const Key('card_checkbox_1')), findsNothing);
    },
  );

  testWidgets('long-press enters selection mode with tapped card selected', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(buildBrowser());

    await tester.longPress(find.byKey(const Key('card_row_2')));
    await tester.pump();

    expect(find.text('1 selected'), findsOneWidget);
    expect(rowBackground(tester, '2'), const Color(0xFFDDE5F3));
    expect(checkboxBackground(tester, '2'), const Color(0xFF1E50A2));
    expect(rowBackground(tester, '1'), Colors.transparent);
  });
}
