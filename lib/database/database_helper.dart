import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();

  static Database? _database;
  static Future<Database>? _databaseFuture;

Future<Database> get database async {
  if (_database != null && _database!.isOpen) {
    return _database!;
  }

  final existingFuture = _databaseFuture;

  if (existingFuture != null) {
    return existingFuture;
  }

  final future = _openDatabase();
  _databaseFuture = future;

  try {
    return await future;
  } catch (e) {
    if (identical(_databaseFuture, future)) {
      _databaseFuture = null;
    }
    rethrow;
  }
}

Future<Database> _openDatabase() async {
  final dbPath = await getDatabasesPath();
  final path = join(dbPath, 'node_database.db');

  final db = await openDatabase(
    path,
    version: 1,
    onConfigure: (db) async {
      await db.execute('PRAGMA foreign_keys = ON');
    },
    onCreate: (db, version) async {
      await _createTables(db);
    },
  );

  _database = db;
  return db;
}

  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE "USER" (
        user_uuid TEXT PRIMARY KEY,
        userName TEXT NOT NULL,
        pseudo TEXT,
        profilePicturePath TEXT,
        is_banned INTEGER NOT NULL DEFAULT 0
          CHECK (is_banned IN (0, 1))
      )
    ''');

    await db.execute('''
      CREATE TABLE CHANNEL (
        channel_id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE TAG (
        tag_id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE
      )
    ''');

    await db.execute('''
      CREATE TABLE USER_TAG (
        user_uuid TEXT NOT NULL,
        tag_id INTEGER NOT NULL,

        PRIMARY KEY (user_uuid, tag_id),

        FOREIGN KEY (user_uuid)
          REFERENCES "USER"(user_uuid)
          ON DELETE CASCADE,

        FOREIGN KEY (tag_id)
          REFERENCES TAG(tag_id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE CHANNEL_TAG (
        channel_id INTEGER NOT NULL,
        tag_id INTEGER NOT NULL,

        PRIMARY KEY (channel_id, tag_id),

        FOREIGN KEY (channel_id)
          REFERENCES CHANNEL(channel_id)
          ON DELETE CASCADE,

        FOREIGN KEY (tag_id)
          REFERENCES TAG(tag_id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE MESSAGE (
        message_id INTEGER PRIMARY KEY AUTOINCREMENT,
        content TEXT NOT NULL,
        creation_date TEXT NOT NULL,
        user_uuid TEXT NOT NULL,
        channel_id INTEGER NOT NULL,

        FOREIGN KEY (user_uuid)
          REFERENCES "USER"(user_uuid),

        FOREIGN KEY (channel_id)
          REFERENCES CHANNEL(channel_id)
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_message_channel
      ON MESSAGE(channel_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_message_user
      ON MESSAGE(user_uuid)
    ''');
  }

  // Liste des tables autorisées
  static const List<String> tables = [
    'USER',
    'CHANNEL',
    'TAG',
    'USER_TAG',
    'CHANNEL_TAG',
    'MESSAGE',
  ];

  // SELECT
  Future<List<Map<String, dynamic>>> getAll(
    String table,
  ) async {
    if (!tables.contains(table)) {
      throw ArgumentError('Table inconnue');
    }

    final db = await database;
    return db.query(table);
  }

  // INSERT
  Future<int> insert(
    String table,
    Map<String, dynamic> data,
  ) async {
    if (!tables.contains(table)) {
      throw ArgumentError('Table inconnue');
    }

    final db = await database;

    return db.insert(
      table,
      data,
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  // UPDATE
  Future<int> update(
    String table,
    Map<String, dynamic> data,
    String where,
    List<Object?> args,
  ) async {
    if (!tables.contains(table)) {
      throw ArgumentError('Table inconnue');
    }

    final db = await database;

    return db.update(
      table,
      data,
      where: where,
      whereArgs: args,
    );
  }

  // DELETE
  Future<int> delete(
    String table,
    String where,
    List<Object?> args,
  ) async {
    if (!tables.contains(table)) {
      throw ArgumentError('Table inconnue');
    }

    final db = await database;

    return db.delete(
      table,
      where: where,
      whereArgs: args,
    );
  }

  // Nombre d'enregistrements
  Future<int> count(String table) async {
    if (!tables.contains(table)) {
      throw ArgumentError('Table inconnue');
    }

    final db = await database;

    final result = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM "$table"',
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  // Transactions
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action,
  ) async {
    final db = await database;
    return db.transaction(action);
  }

  // Informations sur les colonnes
  Future<List<Map<String, dynamic>>> getColumns(
    String table,
  ) async {
    if (!tables.contains(table)) {
      throw ArgumentError('Table inconnue');
    }

    final db = await database;

    return db.rawQuery(
      'PRAGMA table_info("$table")',
    );
  }

  // Fermeture
  Future<void> close() async {
  final db = await database;

  await db.close();

  _database = null;
  _databaseFuture = null;
}
}