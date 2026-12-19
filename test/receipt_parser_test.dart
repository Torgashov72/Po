import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:garantiyka/services/ocr_service.dart';
import 'package:garantiyka/services/receipt_parser.dart';
import 'package:garantiyka/services/text_normalizer.dart';

void main() {
  group('TextNormalizer Tests', () {
    test('normalizeSpaces убирает лишние пробелы и табуляции, сохраняя строки', () {
      const input = '  Кассовый   чек\t\t\n  ООО   "ДНС\u00A0Ритейл"   \n   ИТОГ   950.00  ';
      expect(
        TextNormalizer.normalizeSpaces(input),
        'Кассовый чек\nООО "ДНС Ритейл"\nИТОГ 950.00',
      );
    });

    test('normalizeNumbers исправляет O/l/S/B только внутри числовых последовательностей', () {
      expect(TextNormalizer.normalizeNumbers('ИТОГО: 1ООО.ОО'), 'ИТОГО: 1000.00');
      expect(TextNormalizer.normalizeNumbers('Сумма: 2l5.5O'), 'Сумма: 215.50');
      expect(TextNormalizer.normalizeNumbers('Код: 1S08 и 1B0'), 'Код: 1508 и 180');
      // Не портит названия моделей товаров и бренды
      expect(
        TextNormalizer.normalizeNumbers('Тостер Aceline TS-700, DEXP DCM-1600, Attack Shark V6'),
        'Тостер Aceline TS-700, DEXP DCM-1600, Attack Shark V6',
      );
    });
  });

  group('OcrService Response Parsing Tests', () {
    test('Разбор успешного ответа OCR.space (OCRExitCode == 1)', () {
      final jsonBody = jsonEncode({
        'OCRExitCode': 1,
        'IsErroredOnProcessing': false,
        'ParsedResults': [
          {
            'FileParseExitCode': 1,
            'ParsedText': 'Кассовый чек\r\nООО "ДНС Ритейл"\r\nГарантия - 18 мес',
            'ErrorMessage': '',
            'ErrorDetails': '',
          }
        ],
      });

      final text = OcrService.parseOcrSpaceResponse(jsonBody);
      expect(text, 'Кассовый чек\nООО "ДНС Ритейл"\nГарантия - 18 мес');
    });

    test('Ошибка при OCRExitCode != 1 выбрасывает исключение с описанием', () {
      final jsonBody = jsonEncode({
        'OCRExitCode': 3,
        'IsErroredOnProcessing': true,
        'ErrorMessage': ['Invalid API key'],
        'ErrorDetails': 'Check your key',
      });

      expect(
        () => OcrService.parseOcrSpaceResponse(jsonBody),
        throwsA(predicate((e) => e.toString().contains('Invalid API key'))),
      );
    });

    test('Поддержка формата ParsedTextStatus == 1 с Paragraphs и Lines', () {
      final jsonBody = jsonEncode({
        'ParsedTextStatus': 1,
        'Paragraphs': [
          {
            'Lines': [
              {'LineText': 'Кассовый чек'},
              {'LineText': 'Гарантия - 18 мес'},
            ],
          }
        ],
      });

      final text = OcrService.parseOcrSpaceResponse(jsonBody);
      expect(text, 'Кассовый чек\nГарантия - 18 мес');
    });
  });

  group('ReceiptParser Tests (чистая кириллица)', () {
    late ReceiptParser parser;

    setUp(() {
      parser = ReceiptParser();
    });

    test('1. Дата в будущем -> purchaseDate == null', () {
      const text = '''
Кассовый чек
Дата: 01.01.2035
ИТОГ 1000.00
''';
      final result = parser.parseReceipt(text);
      expect(result.purchaseDate, isNull);
    });

    test('2. Дата «24.09.26 14:44» в будущем относительно текущей даты -> purchaseDate == null', () {
      const text = '''
Кассовый чек
ООО "ДНС Ритейл"
ИТОГ 950.00
24.09.26 14:44
''';
      final result = parser.parseReceipt(
        text,
        referenceDate: DateTime(2026, 5, 1),
      );
      expect(result.purchaseDate, isNull);
    });

    test('3. Дата «04.10.25» корректно распарсится', () {
      const text = '''
04.10.25 17:05
Кассовый чек
ООО "ДНС Ритейл"
ИТОГ 160.00
''';
      final result = parser.parseReceipt(text);
      expect(result.purchaseDate, DateTime(2025, 10, 4));
    });

    test('4. Несколько дат, одна в будущем -> выбирается валидная дата покупки', () {
      const text = '''
Дата производства: 01.01.2035
Дата покупки: 15.09.2025
ИТОГ 1000.00
''';
      final result = parser.parseReceipt(text);
      expect(result.purchaseDate, DateTime(2025, 9, 15));
    });

    test('5. Гарантия 18 месяцев в различных форматах', () {
      expect(
        parser.parseReceipt('Товар\nГарантия - 18 мес\nИТОГ 1000.00').warrantyMonths,
        18,
      );
      expect(
        parser.parseReceipt('Товар\nгарантийный срок 18 месяцев\nИТОГ 1000.00').warrantyMonths,
        18,
      );
      expect(
        parser.parseReceipt('Товар\nгар. 18 мес.\nИТОГ 1000.00').warrantyMonths,
        18,
      );
      expect(
        parser.parseReceipt('Товар\nСрок гарантии: 18 мес\nИТОГ 1000.00').warrantyMonths,
        18,
      );
    });

    test('6. Гарантия 2 года -> 24 месяца', () {
      const text = '''
Ноутбук Lenovo
Гарантия 2 года
ИТОГ 90000.00
''';
      final result = parser.parseReceipt(text);
      expect(result.warrantyMonths, 24);
    });

    test('7. Поиск магазина из списка сетей и по шапке', () {
      expect(parser.parseReceipt('Пятёрочка\nХлеб 50.00\nИТОГ 50.00').shopName, 'Пятёрочка');
      expect(parser.parseReceipt('ООО "ТехноСити"\nИНН 123456\nМышь 500.00').shopName, 'ООО "ТехноСити"');
    });

    test('8. Несколько товаров без цен и разделителей ***', () {
      const text = '''
DNS
Смартфон Samsung A55 5G 8/256 34990.00
Чехол для телефона 990.00
Гарантия 12 месяцев
ИТОГ 35980.00
''';
      final result = parser.parseReceipt(text);
      expect(result.productCandidates, contains('Смартфон Samsung A55 5G 8/256'));
      expect(result.productCandidates, contains('Чехол для телефона'));
      expect(result.productName, 'Смартфон Samsung A55 5G 8/256');
      expect(result.warrantyMonths, 12);
    });

    test('9. Реальный чек ДНС: Кофеварка капельная DEXP DCM-1600, Гарантия - 18 мес', () {
      const text = '''
Кассовый чек
ООО "ДНС Ритейл" 350040, Краснодарский край, г.
Краснодар, ул. Ставропольская, д. 135
Документ Е-16489781
****************************************
Кофеварка капельная DEXP DCM-1600 [900 Вт, 1500 мл, таймер] (Гарантия - 18 мес)
1 x 2 399.00 ................... 2 399.00
НДС 20% 399.83
****************************************
Адрес сервисного центра:
1. Сервисный центр: г. Краснодар, ул. Московская, д. 170
ИТОГ К ОПЛАТЕ ................... 2 399.00
ИТОГ 2399.00
''';
      final result = parser.parseReceipt(text);
      expect(result.shopName, 'DNS');
      expect(result.warrantyMonths, 18);
      expect(result.totalAmount, '2399.00');
      expect(result.productCandidates, contains('Кофеварка капельная DEXP DCM-1600'));
      expect(result.productName, 'Кофеварка капельная DEXP DCM-1600');
      expect(result.productCandidates, isNot(anyElement(contains('Сервисный центр'))));
    });

    test('10. Реальный чек ДНС: Кофеварка DEXP DCM-1600 с переносом строки', () {
      const text = '''
ООО "ДНС Ритейл" 350040, Краснодарский край, г.
Краснодар, ул. Ставропольская, д. 135
Документ Е-16489781
****************************************
Кофеварка капельная DEXP DCM-1600 металл [900 Вт
1500 мл, исп. кофе - молотый, таймер] (Гарантия
- 18 мес)
1 x 2 399.00 ................... 2 399.00
НДС 20% 399.83
****************************************
Адрес сервисного центра:
1. Сервисный центр: г. Краснодар
ИТОГ 2399.00
''';
      final result = parser.parseReceipt(text);
      expect(result.shopName, 'DNS');
      expect(result.warrantyMonths, 18);
      expect(result.totalAmount, '2399.00');
      expect(result.productCandidates, anyElement(contains('Кофеварка капельная DEXP DCM-1600')));
    });

    test('11. Реальный чек ДНС: Тостер Aceline TS-700, Гарантия - 24 мес', () {
      const text = '''
Кассовый чек
ООО "ДНС Ритейл" 350040, Краснодарский край, г.
Краснодар, ул. Ставропольская, д. 135
Документ Е-16659808
****************************************
Тостер Aceline TS-700 [700 Вт, тостов - 2,
черный] (Гарантия - 24 мес)
1 x 950.00 ..................... 950.00
НДС 22% 171.31
****************************************
Адрес сервисного центра:
1. Сервисный центр: г. Краснодар, пр-кт Чекистов
Режим работы: Чт-Пн с 10:00 до 19:00, Вт-Ср выходной
ИТОГ К ОПЛАТЕ .................... 950.00
ИТОГ 950.00
15.09.25 14:44
''';
      final result = parser.parseReceipt(text);
      expect(result.shopName, 'DNS');
      expect(result.warrantyMonths, 24);
      expect(result.totalAmount, '950.00');
      expect(result.purchaseDate, DateTime(2025, 9, 15));
      expect(result.productCandidates, contains('Тостер Aceline TS-700'));
      expect(result.productName, 'Тостер Aceline TS-700');
      expect(result.productCandidates, isNot(anyElement(contains('Сервисный центр'))));
      expect(result.productCandidates, isNot(anyElement(contains('выходной'))));
    });

    test('12. Реальный чек ДНС: Мышь Attack Shark V6, Гарантия - 12 мес', () {
      const text = '''
Кассовый чек
ООО "ДНС Ритейл" 350040, Краснодарский край, г.
Краснодар, ул. Ставропольская, д. 135
Документ Е-16659608
****************************************
Мышь беспроводная/проводная Attack Shark V6
черный [25000 dpi, светодиодная, PixArt PAW3311,
ПО, кнопки - 5] (Гарантия - 12 мес)
1 x 2 399.00 .................. 2 399.00
НДС 22/122 432.61
Признак способа расчета ПРЕДОПЛАТА 100%
****************************************
Адрес сервисного центра:
1. Сервисный центр: СЦ "Юг-Сервис"
ИТОГ 2399.00
''';
      final result = parser.parseReceipt(text);
      expect(result.shopName, 'DNS');
      expect(result.warrantyMonths, 12);
      expect(result.totalAmount, '2399.00');
      expect(result.productCandidates, contains('Мышь беспроводная/проводная Attack Shark V6'));
      expect(result.productName, 'Мышь беспроводная/проводная Attack Shark V6');
    });

    test('13. Реальный чек ДНС с банковским слипом Сбербанка: Фильтры Aceline A20A42, Гарантия - 3 мес', () {
      const text = '''
04.10.25 17:05
ПАО СБЕРБАНК
Оплата
Терминал: 20245668 Мерчант: 961000007742
MIR PAY
Сумма(Руб): 160.00
Комиссия за операцию 0 Руб.
ОДОБРЕНО
Подпись клиента не требуется
24B09747322FC83333B3476068840609F44C48DB
========================================
Кассовый чек
ООО "ДНС Ритейл" 350040, Краснодарский край, г.
Краснодар, ул. Ставропольская, д. 135
Документ Е-16490047
****************************************
Одноразовые бумажные фильтры Aceline A20A42
#2 [Тип: для капельных кофеварок/комплект: 40шт]
(Гарантия - 3 мес)
1 x 160.00 ..................... 160.00
НДС 20% 26.67
****************************************
Адрес сервисного центра:
1. Сервисный центр: г. Краснодар, ул. Московская
2. Сервисный центр: г. Краснодар, ул. Красная, Без выходных
ИТОГ К ОПЛАТЕ 160.00
''';
      final result = parser.parseReceipt(text);
      expect(result.shopName, 'DNS');
      expect(result.purchaseDate, DateTime(2025, 10, 4));
      expect(result.warrantyMonths, 3);
      expect(result.totalAmount, '160.00');
      expect(result.productCandidates, contains('Одноразовые бумажные фильтры Aceline A20A42'));
      expect(result.productName, 'Одноразовые бумажные фильтры Aceline A20A42');
      expect(result.productCandidates, isNot(anyElement(contains('СБЕРБАНК'))));
      expect(result.productCandidates, isNot(anyElement(contains('выходных'))));
      expect(result.productCandidates, isNot(anyElement(contains('Сервисный центр'))));
    });
  });
}
