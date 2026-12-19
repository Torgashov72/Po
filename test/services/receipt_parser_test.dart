import 'package:flutter_test/flutter_test.dart';
import 'package:garantiyka/services/receipt_parser.dart';

void main() {
  group('ReceiptParser Tests', () {
    late ReceiptParser parser;

    setUp(() {
      parser = ReceiptParser();
    });

    test('Корректно извлекает дату покупки и берет последнюю по порядку', () {
      const receiptText = '''
        ООО "МВИДЕО ЭКСПРЕСС"
        ИНН 7707548740
        Кассовый чек № 142
        Смена: 01.10.2024
        Товар: Кофемашина DeLonghi
        Дата: 15.10.2024 18:32
        ИТОГО: 24 990.00
      ''';

      final result = parser.parseReceipt(receiptText);

      expect(result.purchaseDate, isNotNull);
      expect(result.purchaseDate!.day, 15);
      expect(result.purchaseDate!.month, 10);
      expect(result.purchaseDate!.year, 2024);
    });

    test('Корректно парсит двухзначный год (12/05/24)', () {
      const receiptText = '''
        МАГАЗИН СИТИЛИНК
        Чек от 12/05/24 14:15
        ИТОГ = 1450.50
      ''';

      final result = parser.parseReceipt(receiptText);

      expect(result.purchaseDate, isNotNull);
      expect(result.purchaseDate!.day, 12);
      expect(result.purchaseDate!.month, 5);
      expect(result.purchaseDate!.year, 2024);
    });

    test('Корректно находит название магазина из списка популярных', () {
      const receiptText = '''
        ООО «ДНС Ритейл»
        Добро пожаловать в DNS!
        Чек 1452
        Сумма: 3499.00
      ''';

      final result = parser.parseReceipt(receiptText);
      expect(result.shopName, 'DNS');
    });

    test('Корректно распознает популярный магазин М.Видео', () {
      const receiptText = '''
        Кассовый чек 014
        ООО "МВМ"
        М.Видео ТЦ Авиапарк
        Итого: 15990.00
      ''';

      final result = parser.parseReceipt(receiptText);
      expect(result.shopName, 'М.Видео');
    });

    test('Корректно извлекает итоговую сумму с запятой или точкой', () {
      const receiptText = '''
        ПАО "МЕГАФОН"
        Чехол силиконовый 500,00
        Кабель Type-C 990,00
        ИТОГО: 1 490,00
        СПАСИБО ЗА ПОКУПКУ!
      ''';

      final result = parser.parseReceipt(receiptText);

      expect(result.totalAmount, '1490,00');
    });

    test('Распознает срок гарантии в месяцах (12 мес, 18 месяцев)', () {
      const receiptText1 = '''
        DNS
        Ноутбук ASUS TUF
        Гарантия: 12 мес.
        Итого: 89999.00
      ''';
      expect(parser.parseReceipt(receiptText1).warrantyMonths, 12);

      const receiptText2 = '''
        Ситилинк
        Планшет Xiaomi Pad
        Срок гарантии: 18 месяцев
        К оплате: 29990.00
      ''';
      expect(parser.parseReceipt(receiptText2).warrantyMonths, 18);
    });

    test('Распознает срок гарантии в годах (1 год, 2 года, 3 года)', () {
      const receiptText1 = '''
        М.Видео
        Холодильник LG
        Гарантия 1 год
      ''';
      expect(parser.parseReceipt(receiptText1).warrantyMonths, 12);

      const receiptText2 = '''
        Эльдорадо
        Телевизор Samsung
        Срок гарантии: 2 года
      ''';
      expect(parser.parseReceipt(receiptText2).warrantyMonths, 24);

      const receiptText3 = '''
        ВсеИнструменты
        Перфоратор Bosch
        Гарантия: 3 года
      ''';
      expect(parser.parseReceipt(receiptText3).warrantyMonths, 36);
    });

    test('Берет последний срок гарантии, если найдено несколько', () {
      const receiptText = '''
        Гарантия возврата 14 дней
        Товар: Монитор 27"
        Основная гарантия: 24 мес.
      ''';
      expect(parser.parseReceipt(receiptText).warrantyMonths, 24);
    });
  });
}
