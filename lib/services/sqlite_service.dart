import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/health_record_model.dart';

class SqliteService {
  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('chronic_care.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE health_records (
            id TEXT PRIMARY KEY,
            userId TEXT NOT NULL,
            recordTime TEXT NOT NULL,
            period TEXT,
            systolic INTEGER,
            diastolic INTEGER,
            pulse INTEGER,
            glucoseValue REAL,
            glucoseType TEXT,
            riskLevel TEXT,
            isSynced INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS pending_deletes (
            id TEXT PRIMARY KEY,
            userId TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS pending_deletes (
              id TEXT PRIMARY KEY,
              userId TEXT NOT NULL
            )
          ''');
        }
      },
    );
  }

  // Insert locally
  Future<void> insertRecord(HealthRecordModel record) async {
    final db = await database;
    await db.insert(
      'health_records',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // Update locally
  Future<void> updateRecord(HealthRecordModel record) async {
    if (record.id == null || record.id!.isEmpty) return;
    final db = await database;
    await db.insert(
      'health_records',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // Delete locally
  Future<void> deleteRecord(String recordId) async {
    final db = await database;
    await db.delete(
      'health_records',
      where: 'id = ?',
      whereArgs: [recordId],
    );
  }

  // Fetch local records
  Future<List<HealthRecordModel>> getLocalRecords(String userId) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'health_records',
      where: 'userId = ?',
      whereArgs: [userId],
      orderBy: 'recordTime DESC',
    );
    return maps.map((map) => HealthRecordModel.fromMap(map)).toList();
  }

  // Get all pending records that were saved while offline
  Future<List<HealthRecordModel>> getUnsyncedRecords(String userId) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'health_records',
      where: 'userId = ? AND isSynced = 0',
      whereArgs: [userId],
    );
    return maps.map((map) => HealthRecordModel.fromMap(map)).toList();
  }

  // Mark record as synced once pushed to Firestore
  Future<void> markRecordAsSynced(String recordId) async {
    final db = await database;
    await db.update(
      'health_records',
      {'isSynced': 1},
      where: 'id = ?',
      whereArgs: [recordId],
    );
  }

  // Track offline-deleted record IDs so they are deleted on reconnect and never reappear
  Future<void> addPendingDelete(String recordId, String userId) async {
    final db = await database;
    await db.insert(
      'pending_deletes',
      {'id': recordId, 'userId': userId},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<String>> getPendingDeletes(String userId) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      'pending_deletes',
      columns: ['id'],
      where: 'userId = ?',
      whereArgs: [userId],
    );
    return maps.map((m) => m['id'].toString()).toList();
  }

  Future<void> removePendingDelete(String recordId) async {
    final db = await database;
    await db.delete(
      'pending_deletes',
      where: 'id = ?',
      whereArgs: [recordId],
    );
  }
}