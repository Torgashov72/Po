import 'package:flutter_test/flutter_test.dart';
import 'package:garantiyka/models/item.dart';

void main() {
  group('Item Model Tests', () {
    test('Корректно рассчитывает expirationDate с переходом года', () {
      final item = Item(
        name: 'Смартфон',
        shopName: 'DNS',
        purchaseDate: DateTime(2024, 11, 15),
        warrantyMonths: 6, // 15 ноября 2024 + 6 месяцев = 15 мая 2025
        photoPath: '/dummy/path.jpg',
      );

      expect(item.expirationDate.year, 2025);
      expect(item.expirationDate.month, 5);
      expect(item.expirationDate.day, 15);
    });

    test('Корректно обрабатывает крайние дни месяца (31 января + 1 месяц = 28/29 февраля)', () {
      // 2023 год — невисокосный (в феврале 28 дней)
      final item = Item(
        name: 'Наушники',
        shopName: 'М.Видео',
        purchaseDate: DateTime(2023, 1, 31),
        warrantyMonths: 1,
        photoPath: '/dummy/path.jpg',
      );

      expect(item.expirationDate.year, 2023);
      expect(item.expirationDate.month, 2);
      expect(item.expirationDate.day, 28);
    });

    test('Сериализация в Map и десериализация из Map работают без потерь', () {
      final originalItem = Item(
        id: 42,
        name: 'Ноутбук',
        shopName: 'Ситилинк',
        purchaseDate: DateTime(2024, 5, 10, 14, 30),
        warrantyMonths: 24,
        photoPath: '/data/user/receipt_123.jpg',
        createdAt: DateTime(2024, 5, 10, 14, 35),
        isArchived: false,
      );

      final map = originalItem.toMap();
      final recreatedItem = Item.fromMap(map);

      expect(recreatedItem.id, originalItem.id);
      expect(recreatedItem.name, originalItem.name);
      expect(recreatedItem.shopName, originalItem.shopName);
      expect(recreatedItem.purchaseDate, originalItem.purchaseDate);
      expect(recreatedItem.warrantyMonths, originalItem.warrantyMonths);
      expect(recreatedItem.photoPath, originalItem.photoPath);
      expect(recreatedItem.createdAt, originalItem.createdAt);
      expect(recreatedItem.isArchived, originalItem.isArchived);
    });
  });
}
