class Deck {
  final String name;
  final int cardCount;
  final int newCount;
  final int learnCount;
  final int dueCount;

  const Deck({
    required this.name,
    required this.cardCount,
    required this.newCount,
    required this.learnCount,
    required this.dueCount,
  });
}

class StudyCard {
  final String term;
  final String reading;
  final String meaning;
  final String wordClass;
  final String example;
  final String translation;

  const StudyCard({
    required this.term,
    required this.reading,
    required this.meaning,
    required this.wordClass,
    required this.example,
    required this.translation,
  });
}
