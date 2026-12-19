/// Модель элемента гарантии (товар + чек).
class Item {
  final int? id;
  final String name;
  final String shopName;
  final DateTime purchaseDate;
  final int warrantyMonths;
  final String photoPath;
  final DateTime createdAt;
  final bool isArchived;

  Item({
    this.id,
    required this.name,
    required this.shopName,
    required this.purchaseDate,
    required this.warrantyMonths,
    required this.photoPath,
    DateTime? createdAt,
    this.isArchived = false,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Вычисляет дату окончания гарантии с учетом корректного перехода месяцев и високосных лет.
  /// Например: покупка 31 января со сроком 1 месяц завершится 28 (или 29) февраля.
  DateTime get expirationDate {
    final totalMonths = purchaseDate.month + warrantyMonths;
    final yearOffset = (totalMonths - 1) ~/ 12;
    final targetYear = purchaseDate.year + yearOffset;
    final targetMonth = ((totalMonths - 1) % 12) + 1;

    // Определяем максимальное количество дней в целевом месяце
    final maxDaysInTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final targetDay = purchaseDate.day > maxDaysInTargetMonth
        ? maxDaysInTargetMonth
        : purchaseDate.day;

    return DateTime(
      targetYear,
      targetMonth,
      targetDay,
      purchaseDate.hour,
      purchaseDate.minute,
      purchaseDate.second,
      purchaseDate.millisecond,
      purchaseDate.microsecond,
    );
  }

  /// Проверяет, истекла ли гарантия на текущий момент
  bool get isExpired => DateTime.now().isAfter(expirationDate);

  /// Оставшееся количество дней до конца гарантии (отрицательное число, если гарантия истекла)
  int get daysRemaining {
    final now = DateTime.now();
    return expirationDate.difference(now).inDays;
  }

  /// Преобразование объекта в Map для сохранения в базу данных SQLite.
  /// Даты сохраняются в формате ISO 8601 (String), булево значение — как 0 или 1 (INTEGER).
  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'shopName': shopName,
      'purchaseDate': purchaseDate.toIso8601String(),
      'warrantyMonths': warrantyMonths,
      'photoPath': photoPath,
      'createdAt': createdAt.toIso8601String(),
      'isArchived': isArchived ? 1 : 0,
    };
  }

  /// Создание объекта Item из Map (полученного из SQLite).
  factory Item.fromMap(Map<String, dynamic> map) {
    return Item(
      id: map['id'] as int?,
      name: map['name'] as String,
      shopName: map['shopName'] as String,
      purchaseDate: DateTime.parse(map['purchaseDate'] as String),
      warrantyMonths: map['warrantyMonths'] as int,
      photoPath: map['photoPath'] as String,
      createdAt: DateTime.parse(map['createdAt'] as String),
      isArchived: (map['isArchived'] as int? ?? 0) == 1,
    );
  }

  /// Метод копирования с изменением полей (удобно при редактировании или архивации)
  Item copyWith({
    int? id,
    String? name,
    String? shopName,
    DateTime? purchaseDate,
    int? warrantyMonths,
    String? photoPath,
    DateTime? createdAt,
    bool? isArchived,
  }) {
    return Item(
      id: id ?? this.id,
      name: name ?? this.name,
      shopName: shopName ?? this.shopName,
      purchaseDate: purchaseDate ?? this.purchaseDate,
      warrantyMonths: warrantyMonths ?? this.warrantyMonths,
      photoPath: photoPath ?? this.photoPath,
      createdAt: createdAt ?? this.createdAt,
      isArchived: isArchived ?? this.isArchived,
    );
  }

  @override
  String toString() {
    return 'Item(id: $id, name: "$name", shop: "$shopName", warranty: ${warrantyMonths}m, expires: $expirationDate, archived: $isArchived)';
  }
}
