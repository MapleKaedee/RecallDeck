import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  static const databaseName = 'recalldeck.db';
  static const databaseVersion = 4;

  static String deterministicDeckSyncId({
    required String name,
    String? slug,
    int? fallbackId,
    int? fallbackCreatedAt,
  }) {
    if (slug != null && slug.trim().isNotEmpty) {
      return 'catalog:${slug.trim()}';
    }
    if (name == '日常会話') {
      return 'starter:daily-conversation';
    }
    if (name == 'Food & Travel') {
      return 'starter:food-and-travel';
    }
    return 'deck_${fallbackId ?? 0}_${fallbackCreatedAt ?? 0}';
  }

  static Future<Database> open({DatabaseFactory? factory, String? path}) async {
    final options = OpenDatabaseOptions(
      version: databaseVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    if (factory != null) {
      return factory.openDatabase(
        path ?? inMemoryDatabasePath,
        options: options,
      );
    }
    final dbPath = path ?? p.join(await getDatabasesPath(), databaseName);
    return openDatabase(
      dbPath,
      version: databaseVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  static Future<Database> openInMemory(DatabaseFactory factory) {
    return open(factory: factory, path: inMemoryDatabasePath);
  }

  static Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE decks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        slug TEXT UNIQUE,
        sync_id TEXT UNIQUE,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL DEFAULT 0,
        deleted_at INTEGER,
        dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE cards (
        id TEXT PRIMARY KEY,
        deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
        term TEXT NOT NULL,
        reading TEXT NOT NULL,
        meaning TEXT NOT NULL,
        word_class TEXT NOT NULL DEFAULT '',
        example TEXT NOT NULL DEFAULT '',
        translation TEXT NOT NULL DEFAULT '',
        state TEXT NOT NULL DEFAULT 'new',
        due_at INTEGER,
        interval_days INTEGER NOT NULL DEFAULT 0,
        ease_factor REAL NOT NULL DEFAULT 2.5,
        review_count INTEGER NOT NULL DEFAULT 0,
        audio_path TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL DEFAULT 0,
        deleted_at INTEGER,
        dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE review_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sync_id TEXT UNIQUE,
        card_id TEXT NOT NULL REFERENCES cards(id) ON DELETE CASCADE,
        deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
        rating INTEGER NOT NULL,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        reviewed_at INTEGER NOT NULL,
        dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('CREATE INDEX idx_cards_deck_id ON cards(deck_id)');
    await db.execute('CREATE INDEX idx_cards_due_at ON cards(due_at)');
    await db.execute(
      'CREATE INDEX idx_review_logs_reviewed_at ON review_logs(reviewed_at)',
    );
    await db.execute(
      'CREATE INDEX idx_review_logs_deck_id ON review_logs(deck_id)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_decks_sync_id ON decks(sync_id)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_review_logs_sync_id ON review_logs(sync_id)',
    );

    await _createAuthSessionTable(db);
    await _createSyncStateTable(db);
  }

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _createAuthSessionTable(db);
    }
    if (oldVersion < 3) {
      await _upgradeToV3(db);
    }
    if (oldVersion < 4) {
      await _upgradeToV4(db);
    }
  }

  static Future<void> _createAuthSessionTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS auth_session (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        user_id TEXT NOT NULL,
        email TEXT NOT NULL,
        display_name TEXT NOT NULL DEFAULT '',
        access_token TEXT NOT NULL,
        refresh_token TEXT NOT NULL,
        expires_at INTEGER NOT NULL,
        is_admin INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _createSyncStateTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_state (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        user_id TEXT,
        last_synced_at INTEGER,
        last_error TEXT
      )
    ''');
  }

  static Future<Set<String>> _columnNames(Database db, String table) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return rows.map((row) => row['name']! as String).toSet();
  }

  static Future<void> _addColumnIfMissing(
    Database db,
    String table,
    Set<String> columns,
    String columnName,
    String definition,
  ) async {
    if (!columns.contains(columnName)) {
      await db.execute('ALTER TABLE $table ADD COLUMN $columnName $definition');
      columns.add(columnName);
    }
  }

  static Future<void> _upgradeToV3(Database db) async {
    final deckCols = await _columnNames(db, 'decks');
    await _addColumnIfMissing(db, 'decks', deckCols, 'sync_id', 'TEXT');
    await _addColumnIfMissing(
      db,
      'decks',
      deckCols,
      'updated_at',
      'INTEGER NOT NULL DEFAULT 0',
    );
    await _addColumnIfMissing(db, 'decks', deckCols, 'deleted_at', 'INTEGER');
    await _addColumnIfMissing(
      db,
      'decks',
      deckCols,
      'dirty',
      'INTEGER NOT NULL DEFAULT 1',
    );

    final cardCols = await _columnNames(db, 'cards');
    await _addColumnIfMissing(
      db,
      'cards',
      cardCols,
      'updated_at',
      'INTEGER NOT NULL DEFAULT 0',
    );
    await _addColumnIfMissing(db, 'cards', cardCols, 'deleted_at', 'INTEGER');
    await _addColumnIfMissing(
      db,
      'cards',
      cardCols,
      'dirty',
      'INTEGER NOT NULL DEFAULT 1',
    );

    final logCols = await _columnNames(db, 'review_logs');
    await _addColumnIfMissing(db, 'review_logs', logCols, 'sync_id', 'TEXT');
    await _addColumnIfMissing(
      db,
      'review_logs',
      logCols,
      'dirty',
      'INTEGER NOT NULL DEFAULT 1',
    );

    // Backfill decks.sync_id deterministically and deduplicate if needed.
    final deckRows = await db.query(
      'decks',
      columns: ['id', 'name', 'slug', 'sync_id', 'created_at'],
      orderBy: 'id ASC',
    );
    final usedSyncIds = <String>{
      for (final row in deckRows)
        if (row['sync_id'] is String && (row['sync_id'] as String).isNotEmpty)
          row['sync_id'] as String,
    };
    for (final row in deckRows) {
      final existingSyncId = row['sync_id'] as String?;
      if (existingSyncId != null && existingSyncId.isNotEmpty) {
        continue;
      }
      final id = row['id']! as int;
      final candidate = deterministicDeckSyncId(
        name: row['name']! as String,
        slug: row['slug'] as String?,
        fallbackId: id,
        fallbackCreatedAt: row['created_at'] as int?,
      );
      var syncId = candidate;
      if (usedSyncIds.contains(syncId)) {
        syncId = '${candidate}_$id';
      }
      usedSyncIds.add(syncId);
      await db.update(
        'decks',
        {'sync_id': syncId},
        where: 'id = ?',
        whereArgs: [id],
      );
    }

    await db.execute(
      'UPDATE decks SET updated_at = created_at WHERE updated_at = 0',
    );
    await db.execute(
      'UPDATE cards SET updated_at = created_at WHERE updated_at = 0',
    );
    await db.execute(
      "UPDATE review_logs SET sync_id = 'log_' || id || '_' || reviewed_at "
      'WHERE sync_id IS NULL',
    );

    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_decks_sync_id ON decks(sync_id)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_review_logs_sync_id ON review_logs(sync_id)',
    );
    await _createSyncStateTable(db);
  }

  static Future<void> _upgradeToV4(Database db) async {
    final cardCols = await _columnNames(db, 'cards');
    await _addColumnIfMissing(
      db,
      'cards',
      cardCols,
      'audio_path',
      "TEXT NOT NULL DEFAULT ''",
    );
  }
}
