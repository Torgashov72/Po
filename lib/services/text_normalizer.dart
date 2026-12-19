/// Сервис для мягкой нормализации текста чека перед парсингом.
/// Очищает лишние пробелы и исправляет случайные буквенные артефакты (O/l/S/B)
/// исключительно внутри числовых последовательностей (сумм и дат),
/// не затрагивая обычный кириллический и латинский текст.
class TextNormalizer {
  /// Удаляет лишние пробелы, табуляции и неразрывные пробелы, сохраняя структуру строк.
  static String normalizeSpaces(String text) {
    if (text.isEmpty) return text;

    final cleaned = text.replaceAll(RegExp(r'[\t\r\u00A0\u200B\u202F]'), ' ');
    final lines = cleaned.split('\n').map((line) {
      return line.replaceAll(RegExp(r' {2,}'), ' ').trim();
    }).toList();

    return lines.join('\n');
  }

  /// Заменяет буквы O/o/О/о, l/I, S/s, B/b на цифры (0, 1, 5, 8)
  /// только внутри числовых последовательностей (между цифрами или рядом с десятичной точкой).
  static String normalizeNumbers(String text) {
    if (text.isEmpty) return text;

    var result = text;
    String prev;

    do {
      prev = result;

      // Внутри числовой последовательности (между цифрами или в десятичной дроби)
      result = result.replaceAllMapped(
        RegExp(r'(?<=\d)[OОoо](?=\d|[.,]\d|[OОoо]*[.,][OОoо\d])'),
        (_) => '0',
      );
      result = result.replaceAllMapped(
        RegExp(r'(?<=\d[.,])[OОoо](?=\d|[OОoо]|[^\wа-яА-ЯёЁ]|$)'),
        (_) => '0',
      );
      result = result.replaceAllMapped(
        RegExp(r'(?<=\d[.,]\d)[OОoо](?=[^\wа-яА-ЯёЁ]|$)'),
        (_) => '0',
      );
      result = result.replaceAllMapped(RegExp(r'(?<=[.,])[OОoо](?=\d)'), (_) => '0');

      result = result.replaceAllMapped(RegExp(r'(?<=\d)[lI](?=\d|[.,]\d)'), (_) => '1');
      result = result.replaceAllMapped(RegExp(r'(?<=\d[.,])[lI](?=\d)'), (_) => '1');
      result = result.replaceAllMapped(RegExp(r'(?<=[.,])[lI](?=\d)'), (_) => '1');

      result = result.replaceAllMapped(RegExp(r'(?<=\d)[Ss](?=\d|[.,]\d)'), (_) => '5');
      result = result.replaceAllMapped(RegExp(r'(?<=\d[.,])[Ss](?=\d)'), (_) => '5');

      result = result.replaceAllMapped(RegExp(r'(?<=\d)[Bb](?=\d|[.,]\d)'), (_) => '8');
      result = result.replaceAllMapped(RegExp(r'(?<=\d[.,])[Bb](?=\d)'), (_) => '8');
    } while (result != prev);

    return result;
  }

  /// Мягкая нормализация текста чека: пробелы и числа.
  static String normalize(String text) {
    if (text.isEmpty) return text;

    var result = normalizeSpaces(text);
    result = normalizeNumbers(result);
    result = normalizeSpaces(result);

    return result;
  }
}
