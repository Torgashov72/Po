import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

typedef CompressFileFn = Future<String?> Function(
  String sourcePath,
  String targetPath, {
  required int minWidth,
  required int minHeight,
  required int quality,
});

typedef TempDirFn = Future<Directory> Function();

/// Сервис автоматического сжатия фотографий чеков перед отправкой в OCR.space.
/// Уменьшает изображение до лимита 1 МБ (1 000 000 байт) в формате JPEG.
class ImageCompressor {
  static const int defaultMaxSizeBytes = 1000000;

  /// Шаги постепенного сжатия: сначала уменьшаем длинную сторону до 1600px
  /// и снижаем качество (80 -> 70 -> 60), при необходимости сжимаем до 1200px / 50%.
  static const List<({int maxDimension, int quality})> _compressionSteps = [
    (maxDimension: 1600, quality: 80),
    (maxDimension: 1600, quality: 70),
    (maxDimension: 1600, quality: 60),
    (maxDimension: 1200, quality: 50),
  ];

  @visibleForTesting
  static CompressFileFn? compressOverride;

  @visibleForTesting
  static TempDirFn? tempDirOverride;

  /// Сжимает изображение по пути [imagePath], если его размер превышает [maxSizeBytes].
  /// Возвращает исходный путь, если сжатие не требуется, либо путь к временному JPEG-файлу.
  static Future<String> compressIfNeeded(
    String imagePath, {
    int maxSizeBytes = defaultMaxSizeBytes,
  }) async {
    final originalFile = File(imagePath);
    if (!await originalFile.exists()) {
      throw Exception('Файл изображения не найден: $imagePath');
    }

    final originalSize = await originalFile.length();
    if (originalSize <= maxSizeBytes) {
      debugPrint(
        'ImageCompressor: сжатие не требуется — ${_formatSize(originalSize)} (лимит ${_formatSize(maxSizeBytes)})',
      );
      return imagePath;
    }

    debugPrint(
      'ImageCompressor: исходный размер ${_formatSize(originalSize)} > ${_formatSize(maxSizeBytes)}, начинаю сжатие...',
    );

    final tempDir = await (tempDirOverride ?? getTemporaryDirectory)();
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final compressor = compressOverride ?? _defaultCompress;

    for (var i = 0; i < _compressionSteps.length; i++) {
      final step = _compressionSteps[i];
      final targetPath = p.join(
        tempDir.path,
        'ocr_compressed_${timestamp}_step${i + 1}.jpg',
      );

      final resultPath = await compressor(
        imagePath,
        targetPath,
        minWidth: step.maxDimension,
        minHeight: step.maxDimension,
        quality: step.quality,
      );

      if (resultPath == null) {
        continue;
      }

      final compressedFile = File(resultPath);
      if (!await compressedFile.exists()) {
        continue;
      }

      final compressedSize = await compressedFile.length();
      debugPrint(
        'ImageCompressor: шаг ${i + 1} (${step.maxDimension}px, качество ${step.quality}%) — '
        'до: ${_formatSize(originalSize)}, после: ${_formatSize(compressedSize)}',
      );

      if (compressedSize <= maxSizeBytes) {
        return resultPath;
      }

      // Удаляем неудачную промежуточную попытку, если файл всё ещё слишком большой
      await cleanup(resultPath);
    }

    throw Exception('Не удалось сжать изображение до 1 МБ');
  }

  static Future<String?> _defaultCompress(
    String sourcePath,
    String targetPath, {
    required int minWidth,
    required int minHeight,
    required int quality,
  }) async {
    final XFile? compressed = await FlutterImageCompress.compressAndGetFile(
      sourcePath,
      targetPath,
      minWidth: minWidth,
      minHeight: minHeight,
      quality: quality,
      format: CompressFormat.jpeg,
    );
    return compressed?.path;
  }

  /// Удаляет временный сжатый файл [tempPath] после завершения OCR.
  static Future<void> cleanup(String tempPath) async {
    try {
      final file = File(tempPath);
      if (await file.exists()) {
        await file.delete();
        debugPrint('ImageCompressor: удалён временный файл $tempPath');
      }
    } catch (e) {
      debugPrint('ImageCompressor: не удалось удалить временный файл $tempPath: $e');
    }
  }

  static String _formatSize(int bytes) {
    final kb = bytes / 1024;
    final mb = bytes / (1024 * 1024);
    if (mb >= 1.0) {
      return '${mb.toStringAsFixed(2)} МБ ($bytes байт)';
    }
    return '${kb.toStringAsFixed(1)} КБ ($bytes байт)';
  }
}
