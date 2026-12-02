import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/main.dart';

void main() {
  testWidgets('shows deck summary and first deck', (WidgetTester tester) async {
    await tester.pumpWidget(const RecallDeckApp());

    expect(find.text('5 decks · 1,800 cards'), findsOneWidget);
    expect(find.text('JLPT N5 Vocabulary'), findsOneWidget);
  });
}
