import 'package:image_picker/image_picker.dart';

/// Сервис для выбора и съемки фотографий через системную камеру или галерею устройства.
class ImagePickerService {
  final ImagePicker _picker = ImagePicker();

  /// Открывает камеру устройства для съемки чека.
  /// Возвращает путь к временному файлу фото или `null`, если пользователь отменил съемку.
  Future<String?> pickFromCamera() async {
    try {
      final XFile? photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90, // Оптимальный баланс качества для OCR и размера файла
      );
      return photo?.path;
    } catch (e) {
      // Исключения могут возникнуть при отсутствии разрешений на камеру
      return null;
    }
  }

  /// Открывает галерею устройства для выбора существующего фото чека.
  /// Возвращает путь к временному файлу фото или `null`, если выбор был отменен.
  Future<String?> pickFromGallery() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      return image?.path;
    } catch (e) {
      return null;
    }
  }
}
