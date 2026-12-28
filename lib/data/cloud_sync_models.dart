class SyncDeckRecord {
  const SyncDeckRecord({
    required this.syncId,
    required this.name,
    this.slug,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.deletedAtMs,
    this.dirty = false,
  });

  final String syncId;
  final String name;
  final String? slug;
  final int createdAtMs;
  final int updatedAtMs;
  final int? deletedAtMs;
  final bool dirty;

  factory SyncDeckRecord.fromRemoteJson(Map<String, dynamic> json) {
    return SyncDeckRecord(
      syncId: json['sync_id'] as String,
      name: json['name'] as String,
      slug: json['slug'] as String?,
      createdAtMs: (json['created_at_ms'] as num).toInt(),
      updatedAtMs: (json['updated_at_ms'] as num).toInt(),
      deletedAtMs: (json['deleted_at_ms'] as num?)?.toInt(),
      dirty: false,
    );
  }

  Map<String, Object?> toRemoteJson(String userId) {
    return {
      'user_id': userId,
      'sync_id': syncId,
      'name': name,
      'slug': slug,
      'created_at_ms': createdAtMs,
      'updated_at_ms': updatedAtMs,
      'deleted_at_ms': deletedAtMs,
    };
  }
}

class SyncCardRecord {
  const SyncCardRecord({
    required this.id,
    required this.deckSyncId,
    required this.term,
    required this.reading,
    required this.meaning,
    this.wordClass = '',
    this.example = '',
    this.translation = '',
    this.state = 'new',
    this.dueAtMs,
    this.intervalDays = 0,
    this.easeFactor = 2.5,
    this.reviewCount = 0,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.deletedAtMs,
    this.dirty = false,
  });

  final String id;
  final String deckSyncId;
  final String term;
  final String reading;
  final String meaning;
  final String wordClass;
  final String example;
  final String translation;
  final String state;
  final int? dueAtMs;
  final int intervalDays;
  final double easeFactor;
  final int reviewCount;
  final int createdAtMs;
  final int updatedAtMs;
  final int? deletedAtMs;
  final bool dirty;

  factory SyncCardRecord.fromRemoteJson(Map<String, dynamic> json) {
    return SyncCardRecord(
      id: json['id'] as String,
      deckSyncId: json['deck_sync_id'] as String,
      term: json['term'] as String,
      reading: json['reading'] as String,
      meaning: json['meaning'] as String,
      wordClass: (json['word_class'] as String?) ?? '',
      example: (json['example'] as String?) ?? '',
      translation: (json['translation'] as String?) ?? '',
      state: (json['state'] as String?) ?? 'new',
      dueAtMs: (json['due_at_ms'] as num?)?.toInt(),
      intervalDays: (json['interval_days'] as num?)?.toInt() ?? 0,
      easeFactor: (json['ease_factor'] as num?)?.toDouble() ?? 2.5,
      reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
      createdAtMs: (json['created_at_ms'] as num).toInt(),
      updatedAtMs: (json['updated_at_ms'] as num).toInt(),
      deletedAtMs: (json['deleted_at_ms'] as num?)?.toInt(),
      dirty: false,
    );
  }

  Map<String, Object?> toRemoteJson(String userId) {
    return {
      'user_id': userId,
      'id': id,
      'deck_sync_id': deckSyncId,
      'term': term,
      'reading': reading,
      'meaning': meaning,
      'word_class': wordClass,
      'example': example,
      'translation': translation,
      'state': state,
      'due_at_ms': dueAtMs,
      'interval_days': intervalDays,
      'ease_factor': easeFactor,
      'review_count': reviewCount,
      'created_at_ms': createdAtMs,
      'updated_at_ms': updatedAtMs,
      'deleted_at_ms': deletedAtMs,
    };
  }
}

class SyncReviewLogRecord {
  const SyncReviewLogRecord({
    required this.syncId,
    required this.cardId,
    required this.deckSyncId,
    required this.rating,
    required this.durationMs,
    required this.reviewedAtMs,
    this.dirty = false,
  });

  final String syncId;
  final String cardId;
  final String deckSyncId;
  final int rating;
  final int durationMs;
  final int reviewedAtMs;
  final bool dirty;

  factory SyncReviewLogRecord.fromRemoteJson(Map<String, dynamic> json) {
    return SyncReviewLogRecord(
      syncId: json['sync_id'] as String,
      cardId: json['card_id'] as String,
      deckSyncId: json['deck_sync_id'] as String,
      rating: (json['rating'] as num).toInt(),
      durationMs: (json['duration_ms'] as num?)?.toInt() ?? 0,
      reviewedAtMs: (json['reviewed_at_ms'] as num).toInt(),
      dirty: false,
    );
  }

  Map<String, Object?> toRemoteJson(String userId) {
    return {
      'user_id': userId,
      'sync_id': syncId,
      'card_id': cardId,
      'deck_sync_id': deckSyncId,
      'rating': rating,
      'duration_ms': durationMs,
      'reviewed_at_ms': reviewedAtMs,
    };
  }
}

class SyncStateRecord {
  const SyncStateRecord({
    this.userId,
    this.lastSyncedAt,
    this.lastError,
    this.pendingChanges = 0,
  });

  final String? userId;
  final DateTime? lastSyncedAt;
  final String? lastError;
  final int pendingChanges;
}

class PendingSyncBatch {
  const PendingSyncBatch({
    required this.decks,
    required this.cards,
    required this.reviewLogs,
    required this.deletedCardIds,
  });

  final List<SyncDeckRecord> decks;
  final List<SyncCardRecord> cards;
  final List<SyncReviewLogRecord> reviewLogs;
  final List<String> deletedCardIds;

  bool get isEmpty =>
      decks.isEmpty &&
      cards.isEmpty &&
      reviewLogs.isEmpty &&
      deletedCardIds.isEmpty;
}

enum CloudSyncPhase { signedOut, idle, syncing, synced, offline, error }

class CloudSyncUiState {
  const CloudSyncUiState({
    required this.phase,
    this.lastSyncedAt,
    this.pendingChanges = 0,
    this.lastError,
  });

  static const signedOut = CloudSyncUiState(phase: CloudSyncPhase.signedOut);

  final CloudSyncPhase phase;
  final DateTime? lastSyncedAt;
  final int pendingChanges;
  final String? lastError;

  bool get isSyncing => phase == CloudSyncPhase.syncing;
  bool get isOffline => phase == CloudSyncPhase.offline;
  bool get isSignedIn => phase != CloudSyncPhase.signedOut;

  CloudSyncUiState copyWith({
    CloudSyncPhase? phase,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    int? pendingChanges,
    String? lastError,
    bool clearLastError = false,
  }) {
    return CloudSyncUiState(
      phase: phase ?? this.phase,
      lastSyncedAt: clearLastSyncedAt
          ? null
          : (lastSyncedAt ?? this.lastSyncedAt),
      pendingChanges: pendingChanges ?? this.pendingChanges,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }
}
