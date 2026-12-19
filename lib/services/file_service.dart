import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Сервис для работы с локальной файловой системой устройства.
/// Обеспечивает сохранение фотографий чеков из временных папок (кэш камеры/галереи)
/// в постоянную изолированную директорию приложения, а также их безопасное удаление.
class FileService {
  static const String _receiptsFolder = 'receipts';

  /// Копирует изображение чека из временного пути [sourcePath] в постоянное хранилище приложения.
  /// Возвращает абсолютный путь к сохраненному файлу.
  Future<String> saveReceiptImage(String sourcePath) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Исходный файл фото не найден', sourcePath);
    }

    // Получаем постоянную директорию документов приложения
    final appDir = await getApplicationDocumentsDirectory();

    // Создаем подпапку receipts, если она еще не создана
    final receiptsDirectory = Directory(p.join(appDir.path, _receiptsFolder));
    if (!await receiptsDirectory.exists()) {
      await receiptsDirectory.create(recursive: true);
    }

    // Сохраняем расширение исходного файла (.jpg, .png и т.д.)
    final fileExtension = p.extension(sourcePath).isNotEmpty
        ? p.extension(sourcePath)
        : '.jpg';

    // Формируем уникальное имя файла на основе миллисекунд и микросекунд
    final now = DateTime.now();
    final uniqueFileName = 'receipt_${now.millisecondsSinceEpoch}_${now.microsecond}$fileExtension';

    final targetPath = p.join(receiptsDirectory.path, uniqueFileName);

    // Копируем файл во внутреннее хранилище
    final savedFile = await sourceFile.copy(targetPath);

    return savedFile.path;
  }

  /// Удаляет файл изображения чека по указанному пути [filePath].
  /// Если файл отсутствует, метод завершается без ошибок.
  Future<void> deleteReceiptImage(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      // Логируем или обрабатываем ошибку файловой системы
      debugPrint('Ошибка при удалении файла чека: $e');
    }
  }
}
