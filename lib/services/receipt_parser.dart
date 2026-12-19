import 'package:flutter/foundation.dart';
import '../models/parsed_receipt_data.dart';
import 'text_normalizer.dart';

/// Сервис анализа и парсинга текста чека, полученного от OCR.space (Engine 2, rus).
/// Выполняет мягкую нормализацию (пробелы и цифры) и извлекает магазин, дату покупки,
/// срок гарантии, итоговую сумму и названия товаров.
class ReceiptParser {
  /// Список популярных торговых сетей и брендов для приоритетного распознавания магазина
  static const List<String> commonShops = [
    'Пятерочка',
    'Пятёрочка',
    'Магнит',
    'Перекресток',
    'Перекрёсток',
    'Ашан',
    'Лента',
    'DNS',
    'ДНС',
    'М.Видео',
    'МВидео',
    'Эльдорадо',
    'Ситилинк',
    'Citilink',
    'OZON',
    'Озон',
    'Wildberries',
    'Вайлдберриз',
    'WB',
    'Спортмастер',
    'IKEA',
    'Leroy Merlin',
    'Леруа Мерлен',
    'Лемана ПРО',
    'ВкусВилл',
    'Fix Price',
    'Фикс Прайс',
    'Дикси',
    'Красное&Белое',
    'К&Б',
    'Красное и Белое',
    'МТС',
    'МегаФон',
    'Билайн',
    'Tele2',
    'Теле2',
    't2',
    're:Store',
    'Читай-город',
    'Буквоед',
    'Детский мир',
    'Золотое Яблоко',
    'Лэтуаль',
    'Рив Гош',
    'Hoff',
    'Петрович',
    'ВсеИнструменты',
    'ВсеИнструменты.ру',
    'Связной',
    'RBT',
    'Галамарт',
    'Глобус',
    'ОКЕЙ',
    'Верный',
    'Metro',
    'Метро',
  ];

  /// Основной метод парсинга текста чека.
  /// [referenceDate] используется в тестах для детерминированной проверки будущих дат.
  ParsedReceiptData parseReceipt(String rawText, {DateTime? referenceDate}) {
    if (rawText.trim().isEmpty) {
      return const ParsedReceiptData();
    }

    // 1. Мягкая нормализация текста (лишние пробелы и цифры в суммах/датах)
    final normalizedText = TextNormalizer.normalize(rawText);

    // 2. Логирование исходного и нормализованного текста
    debugPrint('Raw OCR text:\n$rawText\n----------------------');
    debugPrint('Normalized text:\n$normalizedText\n----------------------');

    // 3. Парсинг полей по нормализованному тексту
    final shopName = _extractShopName(normalizedText);
    final purchaseDate = _extractPurchaseDate(normalizedText, referenceDate: referenceDate);
    final warrantyMonths = _extractWarrantyMonths(normalizedText);
    final productCandidates = _extractProductCandidates(normalizedText, shopName);
    final productName = productCandidates.isNotEmpty ? productCandidates.first : null;
    final totalAmount = _extractTotalAmount(normalizedText);

    final result = ParsedReceiptData(
      purchaseDate: purchaseDate,
      shopName: shopName,
      totalAmount: totalAmount,
      warrantyMonths: warrantyMonths,
      productName: productName,
      productCandidates: productCandidates,
    );

    debugPrint('Selected purchase date: $purchaseDate');
    debugPrint('Parsed warranty months: $warrantyMonths');
    debugPrint('Parsed product candidates: $productCandidates');
    debugPrint('Selected product name: $productName');
    debugPrint('Parsed shop name: $shopName');
    debugPrint('Parsed total amount: $totalAmount');

    return result;
  }

  /// Поиск срока гарантии в месяцах на чистой кириллице (регистронезависимо).
  /// Поддерживает: «Гарантия - 18 мес», «гарантийный срок 18 месяцев», «гар. 18 мес.», «2 года», «3 мес».
  int? _extractWarrantyMonths(String text) {
    final List<int> foundWarranties = [];

    // Паттерн 1: ключевое слово гарантии, затем число и единица измерения
    final directRegex = RegExp(
      r'(?:гарантийный\s+срок|срок\s+гарантии|гарантия|гар\.?|warranty)[\s\S]{0,35}?(\d{1,3})\s*(месяцев|месяца|месяц|мес\.?|м\.?|года|годов|год|лет|г\.?|months?|mo|years?)(?:\b|[^\wа-яё]|$)',
      caseSensitive: false,
    );

    for (final match in directRegex.allMatches(text)) {
      final valueStr = match.group(1);
      final unitStr = match.group(2);
      if (valueStr != null && unitStr != null) {
        final val = int.tryParse(valueStr);
        if (val != null && val > 0 && val <= 120) {
          foundWarranties.add(_convertToMonths(val, unitStr));
        }
      }
    }

    // Паттерн 2: число и единица измерения, затем ключевое слово гарантии
    // (например, «18 месяцев гарантия», «2 года гарантийный срок»)
    final reverseRegex = RegExp(
      r'(\d{1,3})\s*(месяцев|месяца|месяц|мес\.?|м\.?|года|годов|год|лет|г\.?|months?|mo|years?)\D{0,25}?(?:гарантийный\s+срок|срок\s+гарантии|гарантия|гар\.?|warranty)(?:\b|[^\wа-яё]|$)',
      caseSensitive: false,
    );

    for (final match in reverseRegex.allMatches(text)) {
      final valueStr = match.group(1);
      final unitStr = match.group(2);
      if (valueStr != null && unitStr != null) {
        final val = int.tryParse(valueStr);
        if (val != null && val > 0 && val <= 120) {
          foundWarranties.add(_convertToMonths(val, unitStr));
        }
      }
    }

    if (foundWarranties.isEmpty) return null;

    // Если найдено несколько сроков — берём последний (основной срок гарантии)
    return foundWarranties.last;
  }

  /// Конвертация единиц измерения в месяцы:
  /// мес / месяц / месяцев -> как есть; год / года / лет -> умножить на 12.
  int _convertToMonths(int value, String unit) {
    final u = unit.toLowerCase().replaceAll('.', '').trim();
    if (u.startsWith('мес') || u.startsWith('mo') || u == 'м') {
      return value;
    }
    if (u.startsWith('год') || u.startsWith('лет') || u.startsWith('г') || u.startsWith('y')) {
      return value * 12;
    }
    return value;
  }

  /// Поиск даты покупки.
  /// Собирает все даты, отбрасывает будущие (после сегодня без времени),
  /// отдаёт приоритет строкам со словами «дата», «время», «чек», «продажа», «покупка»,
  /// иначе берёт последнюю валидную дату.
  DateTime? _extractPurchaseDate(String text, {DateTime? referenceDate}) {
    final regex = RegExp(
      r'(?:^|[^\d])([0-3]?\d)\s*[./\-]\s*([0-1]?\d)\s*[./\-]\s*(\d{4}|\d{2})(?:$|[^\d])',
    );

    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final allMatches = regex.allMatches(text).toList();
    final List<DateTime> allFoundDates = [];
    final List<DateTime> rejectedFutureDates = [];
    final List<Map<String, dynamic>> validCandidates = [];

    for (final match in allMatches) {
      final day = int.tryParse(match.group(1) ?? '');
      final month = int.tryParse(match.group(2) ?? '');
      final rawYear = int.tryParse(match.group(3) ?? '');

      if (day == null || month == null || rawYear == null) continue;
      if (month < 1 || month > 12 || day < 1 || day > 31) continue;

      final year = rawYear < 100 ? (2000 + rawYear) : rawYear;
      if (year < 2000) continue;

      final candidate = DateTime(year, month, day);
      // Проверяем, что календарная дата не сместилась (например, 31.02)
      if (candidate.year != year || candidate.month != month || candidate.day != day) {
        continue;
      }

      allFoundDates.add(candidate);

      final candidateDateOnly = DateTime(candidate.year, candidate.month, candidate.day);
      if (candidateDateOnly.isAfter(today)) {
        rejectedFutureDates.add(candidate);
      } else {
        final start = match.start > 30 ? match.start - 30 : 0;
        final end = (match.end + 30 <= text.length) ? match.end + 30 : text.length;
        final surrounding = text.substring(start, end).toLowerCase();

        final hasPriority = surrounding.contains('дата') ||
            surrounding.contains('время') ||
            surrounding.contains('покупк') ||
            surrounding.contains('продаж') ||
            surrounding.contains('чек');

        validCandidates.add({
          'date': candidate,
          'hasPriority': hasPriority,
        });
      }
    }

    debugPrint('Parsed dates: $allFoundDates');
    debugPrint('Rejected future dates: $rejectedFutureDates');

    if (validCandidates.isEmpty) {
      return null;
    }

    final priorityDates = validCandidates.where((c) => c['hasPriority'] == true).toList();
    if (priorityDates.isNotEmpty) {
      return priorityDates.last['date'] as DateTime;
    }

    return validCandidates.last['date'] as DateTime;
  }

  /// Определяет индекс первой строки товаров после разделителя «***» (если он есть после шапки).
  /// Для чеков формата ДНС отсекает шапку и банковский слип до «***».
  int _findItemsStartIndex(List<String> lines) {
    final asteriskRegex = RegExp(r'^\*{3,}$');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      final lower = line.toLowerCase();

      // Если встретился футер раньше разделителя — разделителя товаров нет
      if (lower.contains('адрес сервисного') ||
          lower.startsWith('итог к оплате') ||
          lower == 'итог' ||
          lower.startsWith('итог ')) {
        return 0;
      }

      if (asteriskRegex.hasMatch(line)) {
        // Проверяем, что после этого «***» есть хотя бы одна строка до подвала
        for (var j = i + 1; j < lines.length; j++) {
          final next = lines[j].trim();
          if (next.isEmpty) continue;
          final nextLower = next.toLowerCase();
          if (nextLower.contains('адрес сервисного') || nextLower.startsWith('итог')) {
            return 0;
          }
          return i + 1;
        }
      }
    }
    return 0;
  }

  /// Поиск названий товаров в чеке.
  /// Проходит по строкам между разделителем «***» после шапки и строкой «НДС»/подвалом,
  /// отбрасывает служебные строки, отрезает цену в конце и количество в начале.
  List<String> _extractProductCandidates(String text, String? detectedShopName) {
    final lines = text.split('\n');
    final List<String> candidates = [];

    final stopWords = [
      'инн',
      'кпп',
      'огрн',
      'офд',
      'фн',
      'фд',
      'фпд',
      'фп',
      'рн ккт',
      'зн ккт',
      'ккт',
      'сно',
      'эклз',
      'кассовый чек',
      'кассовый',
      'касса',
      'кассир',
      'смена',
      'чек',
      'приход',
      'расход',
      'итог',
      'итого',
      'всего',
      'к оплате',
      'оплата',
      'наличные',
      'безналичные',
      'безналичными',
      'нал',
      'безнал',
      'карта',
      'сдача',
      'сумма',
      'сумма(руб)',
      'руб',
      'руб.',
      'комиссия',
      'ндс',
      'скидка',
      'телефон',
      'тел.',
      'адрес',
      'пр-кт',
      'проспект',
      'улица',
      'ул.',
      'город',
      'край',
      'область',
      'район',
      'краснодар',
      'москва',
      'владивосток',
      'ростов',
      'место расчетов',
      'сайт',
      'www',
      'http',
      'https',
      'добро пожаловать',
      'спасибо за покупку',
      'спасибо',
      'покупатель',
      'получатель',
      'гарантия',
      'гарантийный',
      'срок гарантии',
      'гар.',
      'гар',
      'warranty',
      'дата',
      'время',
      'документ',
      'ооо',
      'зао',
      'пао',
      'ао',
      'ип',
      'ритейл',
      'днс ритейл',
      'dns ритейл',
      'сбербанк',
      'пао сбербанк',
      'терминал',
      'мерчант',
      'mir pay',
      'mirpay',
      'одобрено',
      'подпись клиента',
      'подпись',
      'номер очереди',
      'очереди',
      'признак способа расчета',
      'предоплата',
      'режим работы',
      'без выходных',
      'выходных',
      'выходной',
      'перерывов',
      'без перерывов',
      'претензий',
      'претензии',
      'информация на сайте',
      'сервисный центр',
      'сервисного центра',
      'сервисный',
      'сервисного',
      'центр',
      'почтовый индекс',
      'индекс',
      'клиент',
      'rrn',
      'к/а',
    ];

    const colorWords = {
      'черный',
      'чёрный',
      'белый',
      'серый',
      'синий',
      'красный',
      'зеленый',
      'зелёный',
      'желтый',
      'жёлтый',
      'розовый',
      'black',
      'white',
      'grey',
      'gray',
    };

    final startIndex = _findItemsStartIndex(lines);
    final hasStartAsterisks = startIndex > 0;
    bool inSpecsBlock = false;

    for (var i = startIndex; i < lines.length; i++) {
      var line = lines[i].trim();
      if (line.isEmpty) continue;

      final initialLower = line.toLowerCase();

      // Останавливаемся на границе раздела товаров: «НДС», второй «***» после товаров,
      // блок сервисных центров или блок итогов.
      if (initialLower.contains('адрес сервисного') ||
          initialLower.contains('сервисный центр') ||
          initialLower.contains('сервисного центра') ||
          initialLower.contains('информация на сайте') ||
          initialLower.contains('адрес для направления') ||
          initialLower.contains('итог к оплате') ||
          initialLower.startsWith('итог') ||
          RegExp(r'^ндс(?:\s|\b|$)', caseSensitive: false).hasMatch(initialLower) ||
          (hasStartAsterisks && candidates.isNotEmpty && RegExp(r'^\*{3,}$').hasMatch(line))) {
        break;
      }

      // 0. Срезаем хвост гарантии в конце строки товара до проверки стоп-слов,
      // например "(Гарантия - 24 мес)" или "(Гарантия" перед переносом строки.
      line = line.replaceFirst(
        RegExp(r'\s*\(\s*(?:гарантийный\s+срок|срок\s+гарантии|гарантия|гар\.?|warranty)[^)]*(?:\)|$)', caseSensitive: false),
        '',
      );

      // Отбрасываем оставшуюся после переноса часть вида "- 18 мес)"
      if (RegExp(r'^\s*[-–—]?\s*\d{1,3}\s*(?:месяцев|месяца|месяц|мес\.?|м\.?|года|годов|год|лет|г\.?|months?|mo|years?)[\.\)]*\s*$', caseSensitive: false).hasMatch(line)) {
        continue;
      }

      // 1. Пропускаем строки-разделители, номера телефонов, hex-хэши и чисто числовые строки
      if (RegExp(r'^[=\-*_#№~.\s]+$').hasMatch(line)) continue;
      if (RegExp(r'^[\d\s.,:/\-+=*#№_~]+$').hasMatch(line)) continue;
      if (RegExp(r'^[0-9A-Fa-f]{16,}$').hasMatch(line)) continue;
      if (RegExp(r'^(?:т\.?|тел\.?)\s*[\+\d\-\(\)\s]+$', caseSensitive: false).hasMatch(line)) continue;

      final lower = line.toLowerCase();

      // Пропускаем многострочные блоки характеристик в квадратных скобках [ ... ]
      if (inSpecsBlock) {
        if (line.contains(']')) {
          inSpecsBlock = false;
        }
        continue;
      }

      // Пропускаем строки-продолжения характеристик/цвета после уже найденного товара
      if (candidates.isNotEmpty &&
          (RegExp(r'^\s*(?:черный|чёрный|белый|серый|синий|красный|[#№]\d+|\d+\s*мл|\d+\s*вт)\b', caseSensitive: false).hasMatch(line) ||
              (line.contains(']') && !line.contains('[')))) {
        if (line.contains('[') && !line.contains(']')) {
          inSpecsBlock = true;
        }
        continue;
      }

      // 2. Пропускаем строку, если она содержит стоп-слово
      final hasStopWord = stopWords.any((sw) =>
          RegExp(r'(^|[^\wа-яё])' + RegExp.escape(sw) + r'([^\wа-яё]|$)').hasMatch(lower));
      if (hasStopWord) continue;

      // 3. Пропускаем совпадение с названием магазина
      if (detectedShopName != null) {
        final dLower = detectedShopName.toLowerCase();
        if (lower.contains(dLower)) continue;
        if (dLower == 'dns' && lower.contains('днс')) continue;
      }
      final isCommonShop = commonShops.any((shop) {
        final sLower = shop.toLowerCase();
        return lower == sLower || (sLower == 'dns' && lower == 'днс');
      });
      if (isCommonShop) continue;

      // 4. Очищаем начало строки от номера позиции и количества ("1. ", "1) ", "2 x ", "2* ")
      line = line.replaceFirst(RegExp(r'^\s*(?:\d+[\.\)]\s*|\d+\s*[xх*]\s*)', caseSensitive: false), '');

      // 5. Очищаем конец строки от цен (" 29999.00", " 1 490,00 руб.", " 950.00")
      line = line.replaceFirst(
        RegExp(r'[\s:=]+(?:\d+(?:[\s\u00A0]\d{3})*|\d+)[.,]\d{2}(?:\s*(?:руб\.?|р\.?|₽))?\s*$', caseSensitive: false),
        '',
      );
      line = line.replaceFirst(
        RegExp(r'[\s:=]+(?:\d+(?:[\s\u00A0]\d{3})*|\d+)\s*(?:руб\.?|р\.?|₽)\s*$', caseSensitive: false),
        '',
      );

      // 6. Убираем внешние кавычки
      var cleaned = line.trim();
      if ((cleaned.startsWith('"') && cleaned.endsWith('"')) ||
          (cleaned.startsWith('«') && cleaned.endsWith('»'))) {
        cleaned = cleaned.substring(1, cleaned.length - 1).trim();
      }

      if (cleaned.contains('[') && !cleaned.contains(']')) {
        inSpecsBlock = true;
      }

      // 7. Проверяем валидность кандидата
      if (cleaned.length >= 3 &&
          RegExp(r'[a-zA-Zа-яА-ЯёЁ]{2,}').hasMatch(cleaned) &&
          !RegExp(r'^\d{1,2}\s*[./\-]\s*\d{1,2}\s*[./\-]\s*\d{2,4}$').hasMatch(cleaned) &&
          !RegExp(r'^\d{1,2}:\d{2}(?::\d{2})?$').hasMatch(cleaned)) {
        // Если есть технические характеристики в скобках [...], сначала добавляем чистое короткое название
        final withoutBrackets = cleaned.replaceFirst(RegExp(r'\s*\[.*?\]?.*$'), '').trim();
        if (withoutBrackets.length >= 3 &&
            !colorWords.contains(withoutBrackets.toLowerCase()) &&
            withoutBrackets != cleaned &&
            !candidates.contains(withoutBrackets)) {
          candidates.add(withoutBrackets);
        }
        if (!colorWords.contains(cleaned.toLowerCase()) && !candidates.contains(cleaned)) {
          candidates.add(cleaned);
        }
      }
    }

    return candidates;
  }

  /// Поиск названия магазина/продавца:
  /// сначала среди известных сетей в нормализованном тексте,
  /// иначе — первая содержательная строка шапки без ИНН/адреса/телефона.
  String? _extractShopName(String text) {
    final lowerText = text.toLowerCase();

    for (final shop in commonShops) {
      final shopLower = shop.toLowerCase();
      final regex = RegExp(
        r'(?:\b|[^\wа-яё])' + RegExp.escape(shopLower) + r'(?:\b|[^\wа-яё])',
        caseSensitive: false,
      );
      if (regex.hasMatch(lowerText) || lowerText.contains(shopLower)) {
        if (shop == 'ДНС') return 'DNS';
        return shop;
      }
    }

    final lines = text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.length >= 3)
        .toList();

    final technicalKeywords = [
      'инн',
      'огрн',
      'кпп',
      'касса',
      'кассир',
      'смена',
      'чек',
      'приход',
      'расход',
      'нал',
      'безнал',
      'итог',
      'сумма',
      'всего',
      'терминал',
      'фд',
      'фп',
      'фпд',
      'фн',
      'ккт',
      'сно',
      'сайт',
      'www',
      'http',
      'добро пожаловать',
      'спасибо за покупку',
      'телефон',
      'тел.',
      'адрес',
      'пр-кт',
      'проспект',
      'улица',
      'ул.',
      'город',
      'область',
      'край',
      'район',
      'владивосток',
      'москва',
      'место расчетов',
      'номер',
      'эклз',
      'покупатель',
      'гаранти',
      'возврат',
      'товар',
      'дата',
      'время',
      'документ',
      'сбербанк',
      'одобрено',
      'mir pay',
    ];

    final shopKeywords = [
      'магазин',
      'маркет',
      'супермаркет',
      'гипермаркет',
      'shop',
      'store',
      'market',
      'ооо',
      'оао',
      'зао',
      'пао',
      'ип',
      'ао',
    ];

    for (final line in lines) {
      final lower = line.toLowerCase();
      if (_isTechnicalLine(line, lower, technicalKeywords)) continue;

      final hasShopKeyword = shopKeywords.any((kw) =>
          RegExp(r'(^|\s|["«])' + RegExp.escape(kw) + r'(\s|["»]|[:.]|$)').hasMatch(lower));

      if (hasShopKeyword) {
        return _cleanShopName(line);
      }
    }

    final candidateLines = lines.take(5);
    for (final line in candidateLines) {
      final lower = line.toLowerCase();
      if (_isTechnicalLine(line, lower, technicalKeywords)) continue;

      final cleaned = _cleanShopName(line);
      if (cleaned.length >= 3) {
        return cleaned;
      }
    }

    return null;
  }

  bool _isTechnicalLine(String line, String lower, List<String> technicalKeywords) {
    if (RegExp(r'^[=\-*_\s]+$').hasMatch(line)) return true;
    if (RegExp(r'^[\d\s.,:/\-]+$').hasMatch(line)) return true;
    return technicalKeywords.any((word) => lower.contains(word));
  }

  String _cleanShopName(String line) {
    var clean = line.trim();
    if ((clean.startsWith('"') && clean.endsWith('"')) ||
        (clean.startsWith('«') && clean.endsWith('»'))) {
      clean = clean.substring(1, clean.length - 1).trim();
    }
    return clean;
  }

  /// Поиск итоговой суммы чека
  String? _extractTotalAmount(String text) {
    final explicitTotalRegex = RegExp(
      r'(?:итого|итог|к\s*оплате|всего|сумма)\s*[:=]?\s*(\d+(?:[\s\u00A0]\d{3})*[,.]\d{2})',
      caseSensitive: false,
    );
    final explicitMatch = explicitTotalRegex.firstMatch(text);
    if (explicitMatch != null) {
      return explicitMatch.group(1)?.replaceAll(RegExp(r'[\s\u00A0]'), '');
    }

    final generalAmountRegex = RegExp(
      r'\b(\d+(?:[\s\u00A0]\d{3})*[,.]\d{2})\b',
    );
    final matches = generalAmountRegex.allMatches(text).toList();
    if (matches.isNotEmpty) {
      final lastAmount = matches.last.group(1);
      return lastAmount?.replaceAll(RegExp(r'[\s\u00A0]'), '');
    }

    return null;
  }
}
