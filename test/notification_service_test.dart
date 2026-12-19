import 'package:flutter_test/flutter_test.dart';
import 'package:garantiyka/models/item.dart';
import 'package:garantiyka/services/notification_service.dart';

void main() {
  group('NotificationService Date Calculation Tests', () {
    test('Рассчитывает дату уведомления как expirationDate - daysBefore в 10:00', () {
      final item = Item(
        id: 1,
        name: 'Кофеварка DEXP DCM-1600',
        shopName: 'DNS',
        purchaseDate: DateTime(2025, 6, 1),
        warrantyMonths: 18, // expirationDate = 2026-12-01
        photoPath: '/tmp/receipt.jpg',
      );

      final reminder = NotificationService.calculateReminderDate(
        item,
        14,
        now: DateTime(2026, 11, 1, 9, 0),
      );

      expect(reminder, DateTime(2026, 11, 17, 10, 0));
    });

    test('Возвращает null, если дата уведомления уже в прошлом', () {
      final item = Item(
        id: 2,
        name: 'Тостер Aceline TS-700',
        shopName: 'DNS',
        purchaseDate: DateTime(2024, 1, 1),
        warrantyMonths: 12, // expirationDate = 2025-01-01
        photoPath: '/tmp/receipt2.jpg',
      );

      final reminder = NotificationService.calculateReminderDate(
        item,
        14,
        now: DateTime(2026, 12, 14, 12, 0),
      );

      expect(reminder, isNull);
    });

    test('Возвращает null, если напоминание на сегодня в 10:00 уже прошло', () {
      final item = Item(
        id: 3,
        name: 'Мышь Attack Shark V6',
        shopName: 'DNS',
        purchaseDate: DateTime(2025, 12, 28),
        warrantyMonths: 12, // expirationDate = 2026-12-28
        photoPath: '/tmp/receipt3.jpg',
      );

      // За 14 дней до 2026-12-28 -> 2026-12-14 10:00, а сейчас уже 2026-12-14 15:00
      final reminder = NotificationService.calculateReminderDate(
        item,
        14,
        now: DateTime(2026, 12, 14, 15, 0),
      );

      expect(reminder, isNull);
    });
  });
}
