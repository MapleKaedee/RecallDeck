import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  static const databaseName = 'recalldeck.db';
  static const databaseVersion = 1;

  static Future<Database> open({DatabaseFactory? factory, String? path}) async {
    final options = OpenDatabaseOptions(
      version: databaseVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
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
        created_at INTEGER NOT NULL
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
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE review_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        card_id TEXT NOT NULL REFERENCES cards(id) ON DELETE CASCADE,
        deck_id INTEGER NOT NULL REFERENCES decks(id) ON DELETE CASCADE,
        rating INTEGER NOT NULL,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        reviewed_at INTEGER NOT NULL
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
  }
}
