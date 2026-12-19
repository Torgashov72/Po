import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../config/api_keys.dart';
import 'image_compressor.dart';

/// Сервис облачного оптического распознавания текста (OCR) через API OCR.space.
/// Использует OCR Engine 2 с официальной поддержкой русского языка (с января 2025 года).
class OcrService {
  static const String _endpoint = 'https://api.ocr.space/parse/image';
  static const Duration _timeout = Duration(seconds: 30);

  /// Распознаёт текст на изображении по пути [imagePath] через OCR.space API.
  ///
  /// Предварительно сжимает изображение до 1 МБ через [ImageCompressor.compressIfNeeded]
  /// и удаляет временный сжатый файл в блоке `finally`.
  /// Не кэширует результат. Бросает [FileNotFoundException] если файл отсутствует,
  /// или [Exception] при отсутствии ключа, ошибке сжатия, таймауте, сетевой ошибке или ошибке OCR.space.
  static Future<String> recognizeText(
    String imagePath, {
    http.Client? client,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw Exception(
        'API-ключ OCR.space не задан. Получите бесплатный ключ на ocr.space и вставьте его в lib/config/api_keys.dart',
      );
    }

    final file = File(imagePath);
    if (!await file.exists()) {
      throw FileNotFoundException('Файл изображения не найден по пути: $imagePath');
    }

    final compressedPath = await ImageCompressor.compressIfNeeded(imagePath);
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    final stopwatch = Stopwatch()..start();

    try {
      final uploadFile = File(compressedPath);
      final bytes = await uploadFile.readAsBytes();
      final ext = p.extension(compressedPath).toLowerCase();
      final fileType = ext == '.png' ? 'PNG' : 'JPG';

      final request = http.MultipartRequest('POST', Uri.parse(_endpoint));
      request.headers['apikey'] = trimmedKey;
      request.fields['apikey'] = trimmedKey;
      request.fields['language'] = 'rus';
      request.fields['OCREngine'] = '2';
      request.fields['isOverlayRequired'] = 'false';
      request.fields['filetype'] = fileType;
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: p.basename(compressedPath),
        ),
      );

      final streamedResponse = await httpClient.send(request).timeout(_timeout);
      final response = await http.Response.fromStream(streamedResponse).timeout(_timeout);
      stopwatch.stop();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'Ошибка сервера OCR.space (HTTP ${response.statusCode}): ${response.reasonPhrase ?? 'неизвестная ошибка'}',
        );
      }

      final recognizedText = parseOcrSpaceResponse(response.body);

      debugPrint('=== OCR.space РЕЗУЛЬТАТ ===');
      debugPrint('Время запроса: ${stopwatch.elapsedMilliseconds} мс (${(stopwatch.elapsedMilliseconds / 1000).toStringAsFixed(2)} сек)');
      debugPrint('Engine: 2, language: rus, filetype: $fileType');
      debugPrint('Распознанный текст:\n$recognizedText\n===========================');

      return recognizedText;
    } on TimeoutException {
      throw Exception('Превышено время ожидания ответа от OCR.space (30 сек). Проверьте интернет-соединение.');
    } on SocketException catch (e) {
      throw Exception('Нет подключения к интернету или сервер OCR.space недоступен: ${e.message}');
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
      if (compressedPath != imagePath) {
        await ImageCompressor.cleanup(compressedPath);
      }
    }
  }

  /// Разбирает JSON-ответ от OCR.space и возвращает склеенный текст.
  @visibleForTesting
  static String parseOcrSpaceResponse(String responseBody) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(responseBody);
    } catch (e) {
      throw Exception('Некорректный JSON-ответ от OCR.space: $e');
    }

    if (decoded is! Map<String, dynamic>) {
      throw Exception('Неожиданный формат ответа от OCR.space');
    }

    // 1. Стандартный формат ответа OCR.space API (OCRExitCode + ParsedResults)
    if (decoded.containsKey('OCRExitCode') || decoded.containsKey('ParsedResults')) {
      final isErrored = decoded['IsErroredOnProcessing'] == true;
      final exitCode = decoded['OCRExitCode'] as int?;
      final topError = _extractErrorText(decoded['ErrorMessage'], decoded['ErrorDetails']);

      if (isErrored || (exitCode != null && exitCode != 1 && exitCode != 2)) {
        throw Exception(
          topError.isNotEmpty
              ? 'Ошибка OCR.space: $topError'
              : 'Ошибка обработки изображения в OCR.space (код $exitCode)',
        );
      }

      final parsedResults = decoded['ParsedResults'];
      if (parsedResults is! List || parsedResults.isEmpty) {
        throw Exception(
          topError.isNotEmpty ? 'Ошибка OCR.space: $topError' : 'OCR.space вернул пустой результат',
        );
      }

      final List<String> pageTexts = [];
      for (final page in parsedResults) {
        if (page is! Map<String, dynamic>) continue;
        final fileExitCode = page['FileParseExitCode'] as int?;
        final parsedText = (page['ParsedText'] as String?) ?? '';

        if (fileExitCode != null && fileExitCode != 1 && parsedText.trim().isEmpty) {
          final pageError = _extractErrorText(page['ErrorMessage'], page['ErrorDetails']);
          throw Exception(
            pageError.isNotEmpty
                ? 'Ошибка распознавания страницы: $pageError'
                : 'Ошибка распознавания страницы (код $fileExitCode)',
          );
        }

        if (parsedText.trim().isNotEmpty) {
          pageTexts.add(parsedText.replaceAll('\r\n', '\n').trimRight());
        }
      }

      return pageTexts.join('\n').trim();
    }

    // 2. Альтернативный формат ответа (ParsedTextStatus + Paragraphs/Lines)
    if (decoded.containsKey('ParsedTextStatus')) {
      final status = decoded['ParsedTextStatus'];
      if (status != 1) {
        final err = _extractErrorText(decoded['Error'] ?? decoded['ErrorMessage'], decoded['ErrorDetails']);
        throw Exception(err.isNotEmpty ? 'Ошибка OCR: $err' : 'Ошибка OCR (статус $status)');
      }

      final paragraphs = decoded['Paragraphs'];
      final List<String> lines = [];
      if (paragraphs is List) {
        for (final paragraph in paragraphs) {
          if (paragraph is Map<String, dynamic> && paragraph['Lines'] is List) {
            for (final line in paragraph['Lines'] as List) {
              if (line is String) {
                lines.add(line);
              } else if (line is Map<String, dynamic>) {
                final text = line['LineText'] ?? line['Text'] ?? line['text'];
                if (text != null) lines.add(text.toString());
              }
            }
          }
        }
      }
      return lines.join('\n').trim();
    }

    throw Exception('Неизвестный формат ответа OCR.space');
  }

  static String _extractErrorText(dynamic errorMessage, dynamic errorDetails) {
    final parts = <String>[];
    if (errorMessage is List) {
      parts.addAll(errorMessage.map((e) => e.toString().trim()).where((s) => s.isNotEmpty));
    } else if (errorMessage != null && errorMessage.toString().trim().isNotEmpty) {
      parts.add(errorMessage.toString().trim());
    }
    if (errorDetails != null && errorDetails.toString().trim().isNotEmpty) {
      parts.add(errorDetails.toString().trim());
    }
    return parts.join(' — ');
  }
}

/// Исключение при отсутствии файла изображения
class FileNotFoundException implements Exception {
  final String message;
  FileNotFoundException(this.message);

  @override
  String toString() => message;
}
