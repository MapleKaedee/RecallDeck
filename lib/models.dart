class Deck {
  final String name;
  final int cardCount;
  final int newCount;
  final int learnCount;
  final int dueCount;
  final String? sourceSlug;

  const Deck({
    required this.name,
    required this.cardCount,
    required this.newCount,
    required this.learnCount,
    required this.dueCount,
    this.sourceSlug,
  });
}

enum CardState { newCard, learning, review }

enum ReviewRating {
  again(1),
  hard(2),
  good(3),
  easy(4);

  const ReviewRating(this.value);

  final int value;
}

class StudyCard {
  final String? id;
  final String term;
  final String reading;
  final String meaning;
  final String wordClass;
  final String example;
  final String translation;
  final CardState state;
  final int intervalDays;
  final double easeFactor;
  final String audioPath;

  const StudyCard({
    this.id,
    required this.term,
    required this.reading,
    required this.meaning,
    required this.wordClass,
    required this.example,
    required this.translation,
    this.state = CardState.newCard,
    this.intervalDays = 0,
    this.easeFactor = 2.5,
    this.audioPath = '',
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
  final String wordClass;
  final String example;
  final String translation;
  final int reviewCount;
  final String audioPath;

  const BrowserCard({
    required this.id,
    required this.term,
    required this.reading,
    required this.meaning,
    required this.dueLabel,
    required this.dueStatus,
    required this.deckName,
    this.wordClass = '',
    this.example = '',
    this.translation = '',
    this.reviewCount = 0,
    this.audioPath = '',
  });

  factory BrowserCard.fromCatalogJson(
    Map<String, dynamic> json, {
    required String deckName,
  }) {
    final rawKey = json['card_key'];
    final id = (rawKey is String && rawKey.isNotEmpty)
        ? rawKey
        : json['id'].toString();
    return BrowserCard(
      id: id,
      term: json['term'] as String,
      reading: json['reading'] as String,
      meaning: json['meaning'] as String,
      dueLabel: 'New',
      dueStatus: CardDueStatus.newCard,
      deckName: deckName,
      wordClass: (json['word_class'] as String?) ?? '',
      example: (json['example'] as String?) ?? '',
      translation: (json['translation'] as String?) ?? '',
      reviewCount: 0,
    );
  }

  BrowserCard copyWith({
    String? id,
    String? term,
    String? reading,
    String? meaning,
    String? dueLabel,
    CardDueStatus? dueStatus,
    String? deckName,
    String? wordClass,
    String? example,
    String? translation,
    int? reviewCount,
    String? audioPath,
  }) {
    return BrowserCard(
      id: id ?? this.id,
      term: term ?? this.term,
      reading: reading ?? this.reading,
      meaning: meaning ?? this.meaning,
      dueLabel: dueLabel ?? this.dueLabel,
      dueStatus: dueStatus ?? this.dueStatus,
      deckName: deckName ?? this.deckName,
      wordClass: wordClass ?? this.wordClass,
      example: example ?? this.example,
      translation: translation ?? this.translation,
      reviewCount: reviewCount ?? this.reviewCount,
      audioPath: audioPath ?? this.audioPath,
    );
  }
}

enum ReviewActivityRange { days30, months3, year1 }

class ReviewActivitySeries {
  final List<int> bars;
  final int dayCount;
  final int yMax;
  final String startLabel;
  final String midLabel;
  final String endLabel;

  const ReviewActivitySeries({
    required this.bars,
    required this.dayCount,
    required this.yMax,
    required this.startLabel,
    required this.midLabel,
    required this.endLabel,
  });

  int get totalReviews {
    var total = 0;
    for (final value in bars) {
      total += value;
    }
    return total;
  }
}

class DeckProgress {
  final String deckName;
  final int learnedPercent;

  const DeckProgress({required this.deckName, required this.learnedPercent});
}

class StudyStreak {
  const StudyStreak({
    required this.currentDays,
    required this.longestDays,
    required this.studiedToday,
    required this.last7DaysStudied,
  });

  static const empty = StudyStreak(
    currentDays: 0,
    longestDays: 0,
    studiedToday: false,
    last7DaysStudied: [false, false, false, false, false, false, false],
  );

  final int currentDays;
  final int longestDays;
  final bool studiedToday;

  /// 7 booleans ordered from oldest (today - 6 days) to newest (today).
  final List<bool> last7DaysStudied;
}

class DeckStatistics {
  final int reviewedToday;
  final int studyMinutes;
  final int recallRatePercent;
  final int newCount;
  final int learningCount;
  final int youngCount;
  final int matureCount;
  final Map<ReviewActivityRange, ReviewActivitySeries> activityByRange;
  final List<DeckProgress> progressRows;

  const DeckStatistics({
    required this.reviewedToday,
    required this.studyMinutes,
    required this.recallRatePercent,
    required this.newCount,
    required this.learningCount,
    required this.youngCount,
    required this.matureCount,
    required this.activityByRange,
    required this.progressRows,
  });

  int get totalCards => newCount + learningCount + youngCount + matureCount;

  int get learnedPercent {
    final total = totalCards;
    if (total == 0) {
      return 0;
    }
    return ((youngCount + matureCount) * 100 / total).round();
  }
}

class CatalogDeck {
  final String slug;
  final String name;
  final String description;
  final String level;
  final int cardCount;
  final String authorName;
  final bool isOfficial;
  final int version;
  final List<BrowserCard> sampleCards;

  const CatalogDeck({
    required this.slug,
    required this.name,
    required this.description,
    required this.level,
    required this.cardCount,
    this.authorName = 'RecallDeck',
    this.isOfficial = true,
    this.version = 1,
    this.sampleCards = const [],
  });

  factory CatalogDeck.fromJson(Map<String, dynamic> json) {
    return CatalogDeck(
      slug: json['slug'] as String,
      name: json['name'] as String,
      description: (json['description'] as String?) ?? '',
      level: json['level'] as String,
      cardCount: (json['card_count'] as num?)?.toInt() ?? 0,
      authorName: (json['author_name'] as String?) ?? 'RecallDeck',
      isOfficial: (json['is_official'] as bool?) ?? true,
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }
}

enum SubmissionStatus { pending, published, rejected, archived }

SubmissionStatus submissionStatusFromString(String raw) {
  return switch (raw.trim().toLowerCase()) {
    'published' => SubmissionStatus.published,
    'rejected' => SubmissionStatus.rejected,
    'archived' => SubmissionStatus.archived,
    _ => SubmissionStatus.pending,
  };
}

extension SubmissionStatusLabels on SubmissionStatus {
  String get apiValue => name;

  String get displayLabel {
    return switch (this) {
      SubmissionStatus.pending => 'Pending',
      SubmissionStatus.published => 'Published',
      SubmissionStatus.rejected => 'Rejected',
      SubmissionStatus.archived => 'Archived',
    };
  }
}

class DeckSubmission {
  const DeckSubmission({
    required this.slug,
    required this.name,
    required this.description,
    required this.level,
    required this.cardCount,
    required this.authorName,
    this.authorId,
    this.isOfficial = false,
    required this.status,
    this.rejectionReason = '',
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
  });

  final String slug;
  final String name;
  final String description;
  final String level;
  final int cardCount;
  final String authorName;
  final String? authorId;
  final bool isOfficial;
  final SubmissionStatus status;
  final String rejectionReason;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory DeckSubmission.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().toUtc();
    final createdRaw = json['created_at'];
    final updatedRaw = json['updated_at'];
    final createdAt = createdRaw is String
        ? (DateTime.tryParse(createdRaw)?.toUtc() ?? now)
        : now;
    final updatedAt = updatedRaw is String
        ? (DateTime.tryParse(updatedRaw)?.toUtc() ?? createdAt)
        : createdAt;
    return DeckSubmission(
      slug: json['slug'] as String,
      name: json['name'] as String,
      description: (json['description'] as String?) ?? '',
      level: json['level'] as String,
      cardCount: (json['card_count'] as num?)?.toInt() ?? 0,
      authorName: (json['author_name'] as String?) ?? 'Community',
      authorId: json['author_id'] as String?,
      isOfficial: (json['is_official'] as bool?) ?? false,
      status: submissionStatusFromString((json['status'] as String?) ?? ''),
      rejectionReason: (json['rejection_reason'] as String?) ?? '',
      version: (json['version'] as num?)?.toInt() ?? 1,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
