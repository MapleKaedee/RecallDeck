import 'dart:convert';
import 'dart:typed_data';

class DeckPackageFormatException implements Exception {
  const DeckPackageFormatException(this.message);

  final String message;

  @override
  String toString() => 'DeckPackageFormatException: $message';
}

class DeckPackageCard {
  const DeckPackageCard({
    required this.term,
    required this.reading,
    required this.meaning,
    this.wordClass = '',
    this.example = '',
    this.translation = '',
  });

  final String term;
  final String reading;
  final String meaning;
  final String wordClass;
  final String example;
  final String translation;

  Map<String, Object?> toJson() => {
    'term': term,
    'reading': reading,
    'meaning': meaning,
    'word_class': wordClass,
    'example': example,
    'translation': translation,
  };

  factory DeckPackageCard.fromJson(Map<String, dynamic> json) {
    final rawTerm = json['term'];
    final rawMeaning = json['meaning'];
    if (rawTerm is! String || rawTerm.trim().isEmpty) {
      throw const DeckPackageFormatException(
        'Each card must include a non-empty term.',
      );
    }
    if (rawMeaning is! String || rawMeaning.trim().isEmpty) {
      throw const DeckPackageFormatException(
        'Each card must include a non-empty meaning.',
      );
    }
    return DeckPackageCard(
      term: rawTerm.trim(),
      reading: _readOptionalString(json['reading']),
      meaning: rawMeaning.trim(),
      wordClass: _readOptionalString(json['word_class']),
      example: _readOptionalString(json['example']),
      translation: _readOptionalString(json['translation']),
    );
  }

  static String _readOptionalString(Object? value) {
    if (value == null) {
      return '';
    }
    if (value is String) {
      return value;
    }
    throw const DeckPackageFormatException('Card text fields must be strings.');
  }
}

class DeckPackage {
  const DeckPackage({
    this.schemaVersion = DeckPackageCodec.currentSchemaVersion,
    required this.exportedAt,
    required this.deckName,
    this.description = '',
    this.level = '',
    this.authorName = '',
    required this.cards,
  });

  final int schemaVersion;
  final DateTime exportedAt;
  final String deckName;
  final String description;
  final String level;
  final String authorName;
  final List<DeckPackageCard> cards;
}

class DeckPackageCodec {
  static const formatId = 'recalldeck.deck';
  static const currentSchemaVersion = 1;
  static const maxFileBytes = 10 * 1024 * 1024;

  static final RegExp _illegalFileChars = RegExp(r'[\\/:*?"<>|]');
  static final RegExp _whitespaceRun = RegExp(r'\s+');
  static final RegExp _asciiUpper = RegExp(r'[A-Z]+');

  static String encodeJsonString(DeckPackage package) {
    final payload = <String, Object?>{
      'format': formatId,
      'schema_version': package.schemaVersion,
      'exported_at': package.exportedAt.toUtc().toIso8601String(),
      'deck': <String, Object?>{
        'name': package.deckName,
        'description': package.description,
        'level': package.level,
        'author_name': package.authorName,
      },
      'cards': package.cards.map((card) => card.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Uint8List encode(DeckPackage package) {
    return Uint8List.fromList(utf8.encode(encodeJsonString(package)));
  }

  static DeckPackage decodeBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const DeckPackageFormatException('The selected file is empty.');
    }
    if (bytes.length > maxFileBytes) {
      throw const DeckPackageFormatException('File is too large (max 10 MB).');
    }
    final String raw;
    try {
      raw = utf8.decode(bytes);
    } on FormatException {
      throw const DeckPackageFormatException(
        'This file is not a valid UTF-8 RecallDeck file.',
      );
    }
    return decodeJsonString(raw);
  }

  static DeckPackage decodeJsonString(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const DeckPackageFormatException(
        'This file is not a valid RecallDeck (.rdeck) deck.',
      );
    }
    if (decoded is! Map) {
      throw const DeckPackageFormatException(
        'This file is not a valid RecallDeck (.rdeck) deck.',
      );
    }
    final root = Map<String, dynamic>.from(decoded);

    if (root['format'] != formatId) {
      throw const DeckPackageFormatException(
        'This file is not a valid RecallDeck (.rdeck) deck.',
      );
    }

    final rawSchemaVersion = root['schema_version'];
    if (rawSchemaVersion is! int) {
      throw const DeckPackageFormatException('Invalid deck schema version.');
    }
    if (rawSchemaVersion > currentSchemaVersion) {
      throw const DeckPackageFormatException(
        'This deck file requires a newer version of RecallDeck.',
      );
    }
    if (rawSchemaVersion < 1) {
      throw const DeckPackageFormatException('Invalid deck schema version.');
    }

    final rawDeck = root['deck'];
    if (rawDeck is! Map) {
      throw const DeckPackageFormatException(
        'Deck metadata is missing or invalid.',
      );
    }
    final deckMap = Map<String, dynamic>.from(rawDeck);
    final rawDeckName = deckMap['name'];
    if (rawDeckName is! String || rawDeckName.trim().isEmpty) {
      throw const DeckPackageFormatException('Deck name is missing or empty.');
    }

    final rawCards = root['cards'];
    if (rawCards is! List || rawCards.isEmpty) {
      throw const DeckPackageFormatException(
        'This deck file contains no cards.',
      );
    }

    final cards = <DeckPackageCard>[];
    for (var i = 0; i < rawCards.length; i++) {
      final entry = rawCards[i];
      if (entry is! Map) {
        throw DeckPackageFormatException('Card #${i + 1} is invalid.');
      }
      try {
        cards.add(DeckPackageCard.fromJson(Map<String, dynamic>.from(entry)));
      } on DeckPackageFormatException catch (error) {
        throw DeckPackageFormatException('Card #${i + 1}: ${error.message}');
      }
    }

    DateTime exportedAt = DateTime.now().toUtc();
    final rawExportedAt = root['exported_at'];
    if (rawExportedAt is String) {
      final parsed = DateTime.tryParse(rawExportedAt);
      if (parsed != null) {
        exportedAt = parsed.toUtc();
      }
    }

    return DeckPackage(
      schemaVersion: rawSchemaVersion,
      exportedAt: exportedAt,
      deckName: rawDeckName.trim(),
      description: deckMap['description'] is String
          ? deckMap['description'] as String
          : '',
      level: deckMap['level'] is String ? deckMap['level'] as String : '',
      authorName: deckMap['author_name'] is String
          ? deckMap['author_name'] as String
          : '',
      cards: cards,
    );
  }

  static String suggestFileName(String deckName) {
    final cleaned = deckName
        .replaceAll(_illegalFileChars, '')
        .trim()
        .replaceAll(_whitespaceRun, '-')
        .replaceAllMapped(_asciiUpper, (match) => match[0]!.toLowerCase());
    final base = cleaned.isEmpty ? 'recalldeck-export' : cleaned;
    return '$base.rdeck';
  }

  static String suggestUniqueDeckName(
    String desiredName,
    Iterable<String> existingNames,
  ) {
    final trimmed = desiredName.trim();
    final normalizedExisting = existingNames
        .map((name) => name.trim().toLowerCase())
        .toSet();
    if (!normalizedExisting.contains(trimmed.toLowerCase())) {
      return trimmed;
    }
    var suffix = 2;
    while (normalizedExisting.contains('$trimmed ($suffix)'.toLowerCase())) {
      suffix++;
    }
    return '$trimmed ($suffix)';
  }
}
