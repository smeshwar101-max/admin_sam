import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';
import '../models/admin_user_model.dart';
import '../models/order_model.dart';
import '../models/project_study_model.dart';
import '../models/store_model.dart';
import 'workspace_repository.dart';

class SqliteWorkspaceRepository implements WorkspaceRepository {
  static const String _dbName = 'sam_energy_workspace.db';
  static const int _dbVersion = 2;

  Database? _database;

  Future<Database> _getDb() async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }

    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);

    _database = await openDatabase(
      fullPath,
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE users (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            phoneOrEmail TEXT NOT NULL,
            role TEXT NOT NULL,
            isActive INTEGER NOT NULL,
            permissionsJson TEXT NOT NULL,
            storeId TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE stores (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            cityOrBranch TEXT NOT NULL,
            managerName TEXT NOT NULL,
            isActive INTEGER NOT NULL,
            ordersCount INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE orders (
            id TEXT PRIMARY KEY,
            storeId TEXT NOT NULL,
            storeName TEXT NOT NULL,
            requesterName TEXT NOT NULL,
            linkedStudyId TEXT,
            totalAmount REAL NOT NULL,
            status TEXT NOT NULL,
            createdAt TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE studies (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            studyType TEXT NOT NULL,
            estimatedTotal REAL NOT NULL,
            notes TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          final columns = await db.rawQuery('PRAGMA table_info(users)');
          final hasStoreId = columns.any((col) => col['name'] == 'storeId');
          if (!hasStoreId) {
            await db.execute('ALTER TABLE users ADD COLUMN storeId TEXT');
          }
        }
      },
    );

    return _database!;
  }

  Future<void> close() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
      _database = null;
    }
  }

  Future<bool> _hasAnyRecords(DatabaseExecutor db) async {
    const tables = ['users', 'stores', 'orders', 'studies'];
    for (final table in tables) {
      final result = await db.rawQuery('SELECT COUNT(*) AS cnt FROM $table');
      final count = Sqflite.firstIntValue(result) ?? 0;
      if (count > 0) return true;
    }
    return false;
  }

  Future<void> seedIfEmpty(WorkspaceSnapshot initialSeed) async {
    final db = await _getDb();
    if (await _hasAnyRecords(db)) return;

    await db.transaction((txn) async {
      for (final user in initialSeed.users) {
        await txn.insert(
          'users',
          _userToRow(user),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final store in initialSeed.stores) {
        await txn.insert(
          'stores',
          _storeToRow(store),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final study in initialSeed.studies) {
        await txn.insert(
          'studies',
          _studyToRow(study),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      for (final order in initialSeed.orders) {
        await txn.insert(
          'orders',
          _orderToRow(order),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });
  }

  Future<String> getDatabaseFilePath() async {
    final dbPath = await getDatabasesPath();
    return p.join(dbPath, _dbName);
  }

  Future<String> exportBackupFile() async {
    final db = await _getDb();
    await db.rawQuery('PRAGMA wal_checkpoint(FULL);');

    final sourcePath = await getDatabaseFilePath();
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw Exception('ملف قاعدة البيانات غير موجود حالياً.');
    }

    final exportDir = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final backupPath =
        p.join(exportDir.path, 'sam_energy_backup_$timestamp.db');

    await sourceFile.copy(backupPath);

    await Share.shareXFiles(
      [XFile(backupPath)],
      text: 'نسخة احتياطية لقاعدة بيانات منصة سام انرجي',
    );

    return backupPath;
  }

  Future<void> restoreFromBackupFile(String backupFilePath) async {
    final backupFile = File(backupFilePath);
    if (!await backupFile.exists()) {
      throw Exception('ملف النسخة الاحتياطية غير موجود.');
    }

    final bytes = await backupFile.openRead(0, 16).fold<List<int>>(
      [],
      (acc, chunk) => acc..addAll(chunk),
    );
    final header = String.fromCharCodes(bytes);
    if (!header.startsWith('SQLite format 3')) {
      throw Exception('الملف المختار ليس ملف قاعدة بيانات SQLite صالحاً.');
    }

    await close();

    final targetPath = await getDatabaseFilePath();
    final targetFile = File(targetPath);

    for (final suffix in ['-wal', '-shm', '-journal']) {
      final sideFile = File('$targetPath$suffix');
      if (await sideFile.exists()) {
        await sideFile.delete();
      }
    }

    if (await targetFile.exists()) {
      await targetFile.delete();
    }

    await backupFile.copy(targetPath);
    await _getDb();
  }

  @override
  Future<WorkspaceSnapshot> loadAll() async {
    final db = await _getDb();

    final userRows = await db.query('users');
    final storeRows = await db.query('stores');
    final orderRows = await db.query('orders', orderBy: 'createdAt DESC');
    final studyRows = await db.query('studies');

    return WorkspaceSnapshot(
      users: userRows.map(_userFromRow).toList(),
      stores: storeRows.map(_storeFromRow).toList(),
      orders: orderRows.map(_orderFromRow).toList(),
      studies: studyRows.map(_studyFromRow).toList(),
    );
  }

  @override
  Future<void> saveUser(AdminUserModel user) async {
    final db = await _getDb();
    await db.insert(
      'users',
      _userToRow(user),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> saveStore(StoreModel store) async {
    final db = await _getDb();
    await db.insert(
      'stores',
      _storeToRow(store),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> saveOrder(OrderModel order) async {
    final db = await _getDb();
    await db.insert(
      'orders',
      _orderToRow(order),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> saveStudy(ProjectStudyModel study) async {
    final db = await _getDb();
    await db.insert(
      'studies',
      _studyToRow(study),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteStudy(String studyId) async {
    final db = await _getDb();
    await db.delete(
      'studies',
      where: 'id = ?',
      whereArgs: [studyId],
    );
  }

  @override
  Future<void> syncAll(WorkspaceSnapshot snapshot) async {
    final db = await _getDb();
    await db.transaction((txn) async {
      for (final user in snapshot.users) {
        await txn.insert(
          'users',
          _userToRow(user),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final store in snapshot.stores) {
        await txn.insert(
          'stores',
          _storeToRow(store),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final study in snapshot.studies) {
        await txn.insert(
          'studies',
          _studyToRow(study),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final order in snapshot.orders) {
        await txn.insert(
          'orders',
          _orderToRow(order),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  @override
  Future<void> syncStores(List<StoreModel> stores) async {
    final db = await _getDb();
    await db.transaction((txn) async {
      for (final store in stores) {
        await txn.insert(
          'stores',
          _storeToRow(store),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Map<String, Object?> _userToRow(AdminUserModel user) => {
        'id': user.id,
        'name': user.name,
        'phoneOrEmail': user.phoneOrEmail,
        'role': user.role,
        'isActive': user.isActive ? 1 : 0,
        'permissionsJson': jsonEncode(user.permissions),
        'storeId': user.storeId,
      };

  AdminUserModel _userFromRow(Map<String, Object?> row) {
    final rawPermissions = jsonDecode(row['permissionsJson'] as String? ?? '[]');
    final permissions =
        (rawPermissions as List).map((item) => item.toString()).toList();
    return AdminUserModel(
      id: row['id'] as String,
      name: row['name'] as String,
      phoneOrEmail: row['phoneOrEmail'] as String,
      role: row['role'] as String,
      isActive: ((row['isActive'] as int?) ?? 0) == 1,
      permissions: permissions,
      storeId: row['storeId'] as String?,
    );
  }

  Map<String, Object?> _storeToRow(StoreModel store) => {
        'id': store.id,
        'name': store.name,
        'cityOrBranch': store.cityOrBranch,
        'managerName': store.managerName,
        'isActive': store.isActive ? 1 : 0,
        'ordersCount': store.ordersCount,
      };

  StoreModel _storeFromRow(Map<String, Object?> row) => StoreModel(
        id: row['id'] as String,
        name: row['name'] as String,
        cityOrBranch: row['cityOrBranch'] as String,
        managerName: row['managerName'] as String,
        isActive: ((row['isActive'] as int?) ?? 0) == 1,
        ordersCount: (row['ordersCount'] as int?) ?? 0,
      );

  Map<String, Object?> _orderToRow(OrderModel order) => {
        'id': order.id,
        'storeId': order.storeId,
        'storeName': order.storeName,
        'requesterName': order.requesterName,
        'linkedStudyId': order.linkedStudyId,
        'totalAmount': order.totalAmount,
        'status': order.status.name,
        'createdAt': order.createdAt.toIso8601String(),
      };

  OrderModel _orderFromRow(Map<String, Object?> row) {
    final statusName = row['status'] as String? ?? OrderStatus.pending.name;
    final parsedStatus = OrderStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => OrderStatus.pending,
    );
    final createdAtStr = row['createdAt'] as String?;
    final parsedDate =
        createdAtStr != null ? DateTime.tryParse(createdAtStr) : null;

    return OrderModel(
      id: row['id'] as String,
      storeId: row['storeId'] as String,
      storeName: row['storeName'] as String,
      requesterName: row['requesterName'] as String,
      linkedStudyId: row['linkedStudyId'] as String?,
      totalAmount: ((row['totalAmount'] as num?) ?? 0).toDouble(),
      status: parsedStatus,
      createdAt: parsedDate ?? DateTime.now(),
    );
  }

  Map<String, Object?> _studyToRow(ProjectStudyModel study) => {
        'id': study.id,
        'title': study.title,
        'studyType': study.studyType,
        'estimatedTotal': study.estimatedTotal,
        'notes': study.notes,
      };

  ProjectStudyModel _studyFromRow(Map<String, Object?> row) => ProjectStudyModel(
        id: row['id'] as String,
        title: row['title'] as String,
        studyType: row['studyType'] as String,
        estimatedTotal: ((row['estimatedTotal'] as num?) ?? 0).toDouble(),
        notes: (row['notes'] as String?) ?? '',
      );
}

