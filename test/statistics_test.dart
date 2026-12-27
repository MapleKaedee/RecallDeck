import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/demo_data.dart';
import 'package:recalldeck/main.dart';
import 'package:recalldeck/models.dart';

void main() {
  test(
    'reviewActivitySummary and cardCountPercentages match FigCraft data',
    () {
      expect(demoAllDeckStatistics.totalCards, 1800);
      expect(demoAllDeckStatistics.learnedPercent, 58);
      expect(
        demoAllDeckStatistics
            .activityByRange[ReviewActivityRange.days30]!
            .totalReviews,
        1441,
      );
      expect(reviewActivitySummary(1441, 30), '1,441 reviews · 48 per day');
      expect(reviewActivitySummary(1, 1), '1 review · 1 per day');
      expect(cardCountPercentages(612, 146, 420, 622), [34, 8, 23, 35]);
      expect(cardCountPercentages(0, 0, 0, 0), [0, 0, 0, 0]);
    },
  );

  Color? rangeBackground(WidgetTester tester, String keyName) {
    return tester.widget<Material>(find.byKey(Key(keyName))).color;
  }

  testWidgets('12 Statistics renders all sections with FigCraft dummy data', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: StatisticsPage()));

    expect(find.text('All decks'), findsOneWidget);
    expect(find.text('Statistics'), findsOneWidget);

    expect(find.text('Reviewed today'), findsOneWidget);
    expect(find.text('24'), findsOneWidget);
    expect(find.text('Study time'), findsOneWidget);
    expect(find.text('4 min'), findsOneWidget);
    expect(find.text('Recall rate'), findsOneWidget);
    expect(find.text('88%'), findsOneWidget);

    expect(find.text('Review activity'), findsOneWidget);
    expect(find.text('1,441 reviews · 48 per day'), findsOneWidget);
    expect(find.text('Oct 8'), findsOneWidget);
    expect(find.text('Oct 22'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    expect(find.text('Card counts'), findsOneWidget);
    expect(find.text('1,800 cards'), findsOneWidget);
    expect(find.text('34%'), findsOneWidget);
    expect(find.text('8%'), findsOneWidget);
    expect(find.text('23%'), findsOneWidget);
    expect(find.text('35%'), findsOneWidget);
    expect(find.text('612'), findsOneWidget);
    expect(find.text('146'), findsOneWidget);
    expect(find.text('420'), findsOneWidget);
    expect(find.text('622'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Food & Travel'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Learning progress'), findsOneWidget);
    expect(find.text('58% learned'), findsOneWidget);
    expect(find.text('JLPT N5 Vocabulary'), findsOneWidget);
    expect(find.text('62%'), findsOneWidget);
    expect(find.text('JLPT N4 Vocabulary'), findsOneWidget);
    expect(find.text('38%'), findsOneWidget);
    expect(find.text('日常会話'), findsOneWidget);
    expect(find.text('55%'), findsOneWidget);
    expect(find.text('漢字の基本'), findsOneWidget);
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('Food & Travel'), findsOneWidget);
    expect(find.text('84%'), findsOneWidget);
  });

  testWidgets('range toggle switches Review activity series and active pill', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: StatisticsPage()));

    expect(rangeBackground(tester, 'stats_range_30d'), const Color(0xFF1E50A2));
    expect(rangeBackground(tester, 'stats_range_3m'), Colors.transparent);
    expect(rangeBackground(tester, 'stats_range_1y'), Colors.transparent);

    await tester.tap(find.byKey(const Key('stats_range_3m')));
    await tester.pump();

    expect(rangeBackground(tester, 'stats_range_3m'), const Color(0xFF1E50A2));
    expect(rangeBackground(tester, 'stats_range_30d'), Colors.transparent);
    expect(find.text('Aug 8'), findsOneWidget);
    expect(find.text('Sep 22'), findsOneWidget);
    expect(find.text('3,875 reviews · 43 per day'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stats_range_1y')));
    await tester.pump();

    expect(rangeBackground(tester, 'stats_range_1y'), const Color(0xFF1E50A2));
    expect(find.text('Nov'), findsOneWidget);
    expect(find.text('May'), findsOneWidget);
    expect(find.text('13,461 reviews · 37 per day'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stats_range_30d')));
    await tester.pump();

    expect(rangeBackground(tester, 'stats_range_30d'), const Color(0xFF1E50A2));
    expect(find.text('1,441 reviews · 48 per day'), findsOneWidget);
  });

  testWidgets('deck dropdown filters Statistics by deck and resets to All', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: StatisticsPage()));

    await tester.tap(find.text('All decks'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('JLPT N5 Vocabulary').last);
    await tester.pumpAndSettle();

    expect(find.text('684 cards'), findsOneWidget);
    expect(find.text('62% learned'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('JLPT N5 Vocabulary'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('All decks').last);
    await tester.pumpAndSettle();

    expect(find.text('1,800 cards'), findsOneWidget);
    expect(find.text('58% learned'), findsOneWidget);
  });
}
