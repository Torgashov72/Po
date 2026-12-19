import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:garantiyka/services/image_compressor.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory testDir;

  setUp(() async {
    testDir = await Directory.systemTemp.createTemp('image_compressor_test_');
    ImageCompressor.tempDirOverride = () async => testDir;
    ImageCompressor.compressOverride = null;
  });

  tearDown(() async {
    ImageCompressor.compressOverride = null;
    ImageCompressor.tempDirOverride = null;
    if (await testDir.exists()) {
      await testDir.delete(recursive: true);
    }
  });

  Future<File> createDummyFile(String name, int sizeBytes) async {
    final file = File(p.join(testDir.path, name));
    await file.writeAsBytes(Uint8List(sizeBytes));
    return file;
  }

  group('ImageCompressor Tests', () {
    test('Файл меньше 1 МБ -> возвращается исходный путь без сжатия', () async {
      final smallFile = await createDummyFile('small_receipt.jpg', 450 * 1024);
      var compressCalled = false;

      ImageCompressor.compressOverride = (sourcePath, targetPath,
          {required minWidth, required minHeight, required quality}) async {
        compressCalled = true;
        return targetPath;
      };

      final resultPath = await ImageCompressor.compressIfNeeded(smallFile.path);

      expect(resultPath, smallFile.path);
      expect(compressCalled, isFalse);
    });

    test('Файл больше 1 МБ -> сжимается до <= 1 МБ и возвращается путь к новому файлу', () async {
      final mediumFile = await createDummyFile('receipt_2mb.jpg', 2 * 1024 * 1024);
      final recordedSteps = <({int minWidth, int minHeight, int quality})>[];

      ImageCompressor.compressOverride = (sourcePath, targetPath,
          {required minWidth, required minHeight, required quality}) async {
        recordedSteps.add((minWidth: minWidth, minHeight: minHeight, quality: quality));
        final outFile = File(targetPath);
        await outFile.writeAsBytes(Uint8List(700 * 1024));
        return outFile.path;
      };

      final resultPath = await ImageCompressor.compressIfNeeded(mediumFile.path);

      expect(resultPath, isNot(mediumFile.path));
      expect(resultPath.endsWith('.jpg'), isTrue);
      expect(await File(resultPath).length(), lessThanOrEqualTo(1000000));
      expect(recordedSteps.length, 1);
      expect(recordedSteps.first.minHeight, 1600);
      expect(recordedSteps.first.quality, 80);

      // Проверяем очистку временного файла
      await ImageCompressor.cleanup(resultPath);
      expect(await File(resultPath).exists(), isFalse);
    });

    test('Очень большой файл (5+ МБ) -> сжимается по шагам (80 -> 70 -> 60 -> 50) до <= 1 МБ', () async {
      final hugeFile = await createDummyFile('receipt_6mb.png', 6 * 1024 * 1024);
      final recordedQualities = <int>[];
      final intermediatePaths = <String>[];

      ImageCompressor.compressOverride = (sourcePath, targetPath,
          {required minWidth, required minHeight, required quality}) async {
        recordedQualities.add(quality);
        intermediatePaths.add(targetPath);

        final outFile = File(targetPath);
        // Первые 3 попытки (80, 70, 60) остаются > 1 МБ, 4-я (1200px, 50%) укладывается в лимит
        final simulatedSize = quality == 50 ? 650 * 1024 : 1200 * 1024;
        await outFile.writeAsBytes(Uint8List(simulatedSize));
        return outFile.path;
      };

      final resultPath = await ImageCompressor.compressIfNeeded(hugeFile.path);

      expect(recordedQualities, [80, 70, 60, 50]);
      expect(await File(resultPath).length(), lessThanOrEqualTo(1000000));
      // Промежуточные неудачные попытки удалены, сохранён только итоговый файл
      expect(await File(intermediatePaths[0]).exists(), isFalse);
      expect(await File(intermediatePaths[1]).exists(), isFalse);
      expect(await File(intermediatePaths[2]).exists(), isFalse);
      expect(await File(resultPath).exists(), isTrue);
    });

    test('Если не удалось сжать <= 1 МБ на всех шагах -> бросает исключение', () async {
      final hugeFile = await createDummyFile('uncompressible.png', 8 * 1024 * 1024);

      ImageCompressor.compressOverride = (sourcePath, targetPath,
          {required minWidth, required minHeight, required quality}) async {
        final outFile = File(targetPath);
        await outFile.writeAsBytes(Uint8List(1500 * 1024));
        return outFile.path;
      };

      expect(
        () => ImageCompressor.compressIfNeeded(hugeFile.path),
        throwsA(predicate((e) => e.toString().contains('Не удалось сжать изображение до 1 МБ'))),
      );
    });
  });
}
