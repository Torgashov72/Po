import 'package:flutter_test/flutter_test.dart';
import 'package:garantiyka/services/text_normalizer.dart';

void main() {
  group('TextNormalizer Tests', () {
    test('1. Нормализация чисел (1ООО.ОО -> 1000.00)', () {
      const input = '1ООО.ОО'; // Кириллические О
      final result = TextNormalizer.normalizeNumbers(input);
      expect(result, '1000.00');
    });

    test('2. Нормализация O/l/S/B только внутри числовых последовательностей', () {
      expect(TextNormalizer.normalizeNumbers('2l5.5O'), '215.50');
      expect(TextNormalizer.normalizeNumbers('1S0 и 1B0'), '150 и 180');
    });

    test('3. Нормализация пробелов (Товар   1000.00   руб.)', () {
      const input = 'Товар   1000.00   руб.';
      final result = TextNormalizer.normalizeSpaces(input);
      expect(result, 'Товар 1000.00 руб.');
    });

    test('4. Комплексная мягкая нормализация normalize()', () {
      const input = '''
        Пятёрочка   
        гарантия 18   месяцев
        ИТОГ:  1ООО.ОО   руб.
      ''';
      final result = TextNormalizer.normalize(input);
      expect(result, contains('Пятёрочка'));
      expect(result, contains('гарантия 18 месяцев'));
      expect(result, contains('ИТОГ: 1000.00 руб.'));
    });

    test('5. Сохранение чистых английских и русских названий брендов и моделей', () {
      const input = 'DNS Магазин Наушники Sony WH-1000XM5 Кофеварка DEXP DCM-1600';
      final result = TextNormalizer.normalize(input);
      expect(result, input);
    });

    test('6. Не превращает "ООО" в нули, если нет цифр рядом', () {
      const input = 'ООО «ДНС Ритейл»';
      final result = TextNormalizer.normalizeNumbers(input);
      expect(result, 'ООО «ДНС Ритейл»');
    });
  });
}
