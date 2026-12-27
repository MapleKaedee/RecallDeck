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

enum CardDueStatus { dueToday, learn, newCard, scheduled }

class BrowserCard {
  final String id;
  final String term;
  final String reading;
  final String meaning;
  final String dueLabel;
  final CardDueStatus dueStatus;
  final String deckName;
  final String example;
  final String translation;
  final int reviewCount;

  const BrowserCard({
    required this.id,
    required this.term,
    required this.reading,
    required this.meaning,
    required this.dueLabel,
    required this.dueStatus,
    required this.deckName,
    this.example = '',
    this.translation = '',
    this.reviewCount = 0,
  });

  BrowserCard copyWith({
    String? id,
    String? term,
    String? reading,
    String? meaning,
    String? dueLabel,
    CardDueStatus? dueStatus,
    String? deckName,
    String? example,
    String? translation,
    int? reviewCount,
  }) {
    return BrowserCard(
      id: id ?? this.id,
      term: term ?? this.term,
      reading: reading ?? this.reading,
      meaning: meaning ?? this.meaning,
      dueLabel: dueLabel ?? this.dueLabel,
      dueStatus: dueStatus ?? this.dueStatus,
      deckName: deckName ?? this.deckName,
      example: example ?? this.example,
      translation: translation ?? this.translation,
      reviewCount: reviewCount ?? this.reviewCount,
    );
  }
}
