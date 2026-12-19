import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../models/item.dart';

/// Синглтон-класс для управления локальной базой данных SQLite.
class DatabaseHelper {
  static const _databaseName = 'garantiyka.db';
  static const _databaseVersion = 1;
  static const tableName = 'items';

  // Имена колонок в таблице
  static const columnId = 'id';
  static const columnName = 'name';
  static const columnShopName = 'shopName';
  static const columnPurchaseDate = 'purchaseDate';
  static const columnWarrantyMonths = 'warrantyMonths';
  static const columnPhotoPath = 'photoPath';
  static const columnCreatedAt = 'createdAt';
  static const columnIsArchived = 'isArchived';

  // Приватный конструктор для паттерна Singleton
  DatabaseHelper._internal();

  // Глобальная точка доступа к единственному экземпляру
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static Database? _database;

  /// Геттер базы данных с ленивой инициализацией
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Инициализация БД и получение пути в постоянном хранилище приложения
  Future<Database> _initDatabase() async {
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final path = join(documentsDirectory.path, _databaseName);

    return await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
    );
  }

  /// Создание таблицы items при первом запуске приложения
  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableName (
        $columnId INTEGER PRIMARY KEY AUTOINCREMENT,
        $columnName TEXT NOT NULL,
        $columnShopName TEXT NOT NULL,
        $columnPurchaseDate TEXT NOT NULL,
        $columnWarrantyMonths INTEGER NOT NULL,
        $columnPhotoPath TEXT NOT NULL,
        $columnCreatedAt TEXT NOT NULL,
        $columnIsArchived INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  /// Создать запись о товаре (Create).
  /// Возвращает сгенерированный базой данных id.
  Future<int> insertItem(Item item) async {
    final db = await database;
    return await db.insert(
      tableName,
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Получить конкретный товар по его id (Read).
  /// Возвращает null, если запись не найдена.
  Future<Item?> getItem(int id) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      tableName,
      where: '$columnId = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (maps.isNotEmpty) {
      return Item.fromMap(maps.first);
    }
    return null;
  }

  /// Получить список всех товаров (Read).
  /// Параметр [includeArchived] указывает, нужно ли включать архивированные товары.
  Future<List<Item>> getAllItems({bool includeArchived = false}) async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      tableName,
      where: includeArchived ? null : '$columnIsArchived = 0',
      orderBy: '$columnPurchaseDate DESC',
    );

    return List.generate(maps.length, (i) => Item.fromMap(maps[i]));
  }

  /// Обновить данные товара (Update).
  /// Возвращает количество затронутых строк.
  Future<int> updateItem(Item item) async {
    if (item.id == null) {
      throw ArgumentError('Невозможно обновить запись без ID');
    }
    final db = await database;
    return await db.update(
      tableName,
      item.toMap(),
      where: '$columnId = ?',
      whereArgs: [item.id],
    );
  }

  /// Удалить товар по ID (Delete).
  /// Возвращает количество удаленных строк.
  Future<int> deleteItem(int id) async {
    final db = await database;
    return await db.delete(
      tableName,
      where: '$columnId = ?',
      whereArgs: [id],
    );
  }

  /// Закрыть соединение с БД при завершении работы
  Future<void> close() async {
    final db = await database;
    await db.close();
  }
}
