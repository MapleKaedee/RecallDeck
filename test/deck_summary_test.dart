import 'package:flutter_test/flutter_test.dart';

import 'package:recalldeck/main.dart';

void main() {
  test('summarizes 5 decks and 1,800 cards', () {
    expect(deckSummary(5, 1800), '5 decks · 1,800 cards');
  });

  test('summarizes 1 deck and 1 card', () {
    expect(deckSummary(1, 1), '1 deck · 1 card');
  });
}
