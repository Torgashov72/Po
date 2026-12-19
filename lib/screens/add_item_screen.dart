import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../database/database_helper.dart';
import '../models/item.dart';
import '../services/file_service.dart';
import '../services/image_picker_service.dart';
import '../services/notification_service.dart';
import '../services/ocr_service.dart';
import '../services/receipt_parser.dart';

/// Экран создания или редактирования записи о товаре и гарантии.
/// Поддерживает предварительный просмотр фото, отложенный запуск OCR,
/// выбор распознанных товаров через чипы и ручной ввод гарантии.
class AddItemScreen extends StatefulWidget {
  final Item? existingItem;

  const AddItemScreen({
    super.key,
    this.existingItem,
  });

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends State<AddItemScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _shopController = TextEditingController();
  final _customWarrantyController = TextEditingController();

  DateTime _purchaseDate = DateTime.now();
  int _warrantyMonths = 12; // По умолчанию 1 год
  bool _isCustomWarranty = false;

  // Найденные кандидаты на название товара из чека
  List<String> _productCandidates = [];

  // Путь к только что выбранному временному фото (до подтверждения OCR)
  String? _selectedImagePath;

  // Путь к сохраненному постоянному фото
  String? _photoPath;

  bool _isProcessingOcr = false;
  bool _isOcrDone = false;
  bool _isSaving = false;
  bool _hasUserSelectedDate = false;
  bool _hasUserSelectedWarranty = false;

  final _imagePickerService = ImagePickerService();
  final _receiptParser = ReceiptParser();
  final _fileService = FileService();

  // Стандартные фиксированные варианты срока гарантии в месяцах
  static const List<int> _standardWarrantyValues = [1, 3, 6, 12, 18, 24, 36, 60];

  final List<Map<String, dynamic>> _warrantyOptions = [
    {'label': '1 месяц', 'value': 1},
    {'label': '3 месяца', 'value': 3},
    {'label': '6 месяцев', 'value': 6},
    {'label': '1 год (12 мес.)', 'value': 12},
    {'label': '18 месяцев (1.5 года)', 'value': 18},
    {'label': '2 года (24 мес.)', 'value': 24},
    {'label': '3 года (36 мес.)', 'value': 36},
    {'label': '5 лет (60 мес.)', 'value': 60},
    {'label': 'Другое количество месяцев', 'value': -1},
  ];

  @override
  void initState() {
    super.initState();
    if (widget.existingItem != null) {
      final item = widget.existingItem!;
      _nameController.text = item.name;
      _shopController.text = item.shopName;
      _purchaseDate = item.purchaseDate;
      _photoPath = item.photoPath;
      _hasUserSelectedDate = true;
      _hasUserSelectedWarranty = true;

      if (_standardWarrantyValues.contains(item.warrantyMonths)) {
        _warrantyMonths = item.warrantyMonths;
        _isCustomWarranty = false;
      } else {
        _warrantyMonths = -1;
        _isCustomWarranty = true;
        _customWarrantyController.text = item.warrantyMonths.toString();
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _shopController.dispose();
    _customWarrantyController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year.toString();
    return '$day.$month.$year';
  }

  /// Открытие меню выбора источника (камера или галерея)
  Future<void> _showImageSourcePicker() async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Сфотографировать чек'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(fromCamera: true);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Выбрать из галереи'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(fromCamera: false);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  /// 1-й шаг: Пользователь выбирает фото (показывается превью без немедленного OCR)
  Future<void> _pickImage({required bool fromCamera}) async {
    final rawImagePath = fromCamera
        ? await _imagePickerService.pickFromCamera()
        : await _imagePickerService.pickFromGallery();

    if (rawImagePath == null) return;

    setState(() {
      _selectedImagePath = rawImagePath;
      _isOcrDone = false;
    });
  }

  /// Удаление выбранного фото
  void _removeSelectedImage() {
    setState(() {
      _selectedImagePath = null;
      _photoPath = null;
      _isOcrDone = false;
      _productCandidates.clear();
    });
  }

  /// 2-й шаг: Запуск OCR по явному подтверждению пользователя
  Future<void> _runOcrOnSelectedImage() async {
    final pathToAnalyze = _selectedImagePath ?? _photoPath;
    if (pathToAnalyze == null) return;

    setState(() {
      _isProcessingOcr = true;
    });

    try {
      final stopwatch = Stopwatch()..start();

      // Сохраняем фото в постоянную изолированную папку
      final permanentPath = await _fileService.saveReceiptImage(pathToAnalyze);

      // Запускаем облачный OCR через OCR.space
      final rawText = await OcrService.recognizeText(permanentPath);

      if (rawText.trim().isEmpty) {
        stopwatch.stop();
        await HapticFeedback.errorNotification();
        if (mounted) {
          setState(() {
            _photoPath = permanentPath;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Не удалось распознать текст. Попробуйте при лучшем освещении',
              ),
              backgroundColor: Colors.orange.shade800,
              duration: const Duration(seconds: 5),
              action: SnackBarAction(
                label: 'Повторить',
                textColor: Colors.white,
                onPressed: _runOcrOnSelectedImage,
              ),
            ),
          );
        }
        return;
      }

      // Парсим чек
      final parsedData = _receiptParser.parseReceipt(rawText);

      stopwatch.stop();
      debugPrint('OCR и парсинг завершены за ${stopwatch.elapsedMilliseconds} мс (${(stopwatch.elapsedMilliseconds / 1000).toStringAsFixed(2)} сек)');
      await HapticFeedback.lightImpact();

      setState(() {
        _photoPath = permanentPath;
        _isOcrDone = true;

        // Автозаполнение названия магазина (только если поле пустое)
        if (parsedData.shopName != null && _shopController.text.trim().isEmpty) {
          _shopController.text = parsedData.shopName!;
        }

        // Автозаполнение списка кандидатов товаров
        _productCandidates = parsedData.productCandidates;

        // Если поле названия пустое — заполняем автоматически первым найденным товаром
        if (parsedData.productName != null && _nameController.text.trim().isEmpty) {
          _nameController.text = parsedData.productName!;
        }

        // Автозаполнение даты покупки (только если пользователь не выбрал дату вручную)
        if (parsedData.purchaseDate != null && !_hasUserSelectedDate) {
          _purchaseDate = parsedData.purchaseDate!;
        }

        // Автозаполнение срока гарантии (только если пользователь не менял его вручную)
        if (parsedData.warrantyMonths != null && !_hasUserSelectedWarranty) {
          final months = parsedData.warrantyMonths!;
          if (_standardWarrantyValues.contains(months)) {
            _warrantyMonths = months;
            _isCustomWarranty = false;
            _customWarrantyController.clear();
          } else {
            _warrantyMonths = -1;
            _isCustomWarranty = true;
            _customWarrantyController.text = months.toString();
          }
        }
      });

      if (mounted) {
        final List<String> recognizedFields = [];
        if (parsedData.productName != null) recognizedFields.add('Товар');
        if (parsedData.shopName != null) recognizedFields.add('Магазин');
        if (parsedData.purchaseDate != null) recognizedFields.add('Дата');
        if (parsedData.totalAmount != null) recognizedFields.add('Сумма (${parsedData.totalAmount} ₽)');
        if (parsedData.warrantyMonths != null) recognizedFields.add('Гарантия (${parsedData.warrantyMonths} мес.)');
        if (_productCandidates.length > 1) {
          recognizedFields.add('Найдено товаров: ${_productCandidates.length}');
        }

        if (recognizedFields.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Распознано: ${recognizedFields.join(", ")}'),
              backgroundColor: Colors.teal.shade700,
              duration: const Duration(seconds: 3),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Текст чека распознан, но поля заполните вручную'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      await HapticFeedback.errorNotification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка при распознавании: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 6),
            action: SnackBarAction(
              label: 'Повторить',
              textColor: Colors.white,
              onPressed: _runOcrOnSelectedImage,
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingOcr = false;
        });
      }
    }
  }

  /// Выбор даты покупки через системный календарь.
  /// Ограничение: дата покупки НЕ может быть в будущем (lastDate: DateTime.now()).
  Future<void> _selectPurchaseDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _purchaseDate.isAfter(today) ? today : _purchaseDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (picked != null) {
      setState(() {
        _purchaseDate = picked;
        _hasUserSelectedDate = true;
      });
    }
  }

  /// Сохранение товара в базу данных с валидацией
  Future<void> _saveItem() async {
    if (!_formKey.currentState!.validate()) {
      await HapticFeedback.errorNotification();
      return;
    }

    // Валидация даты: не должна быть в будущем
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final purchaseDay = DateTime(_purchaseDate.year, _purchaseDate.month, _purchaseDate.day);
    if (purchaseDay.isAfter(today)) {
      await HapticFeedback.errorNotification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Дата покупки не может быть в будущем'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    // Определение итогового количества месяцев гарантии
    int finalWarrantyMonths = _warrantyMonths;
    if (_isCustomWarranty) {
      final customVal = int.tryParse(_customWarrantyController.text.trim());
      if (customVal == null || customVal < 1 || customVal > 120) {
        await HapticFeedback.errorNotification();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Укажите срок гарантии от 1 до 120 месяцев'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
      finalWarrantyMonths = customVal;
    }

    // Если фото выбрано, но OCR не запускался — копируем файл в постоянную память
    if (_photoPath == null && _selectedImagePath != null) {
      try {
        _photoPath = await _fileService.saveReceiptImage(_selectedImagePath!);
      } catch (e) {
        // ignore
      }
    }

    if (_photoPath == null) {
      await HapticFeedback.errorNotification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Пожалуйста, прикрепите фото чека'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final notifyDays = await NotificationService.getConfiguredNotifyDays();
      if (widget.existingItem == null) {
        final newItem = Item(
          name: _nameController.text.trim(),
          shopName: _shopController.text.trim(),
          purchaseDate: _purchaseDate,
          warrantyMonths: finalWarrantyMonths,
          photoPath: _photoPath!,
        );
        final newId = await DatabaseHelper.instance.insertItem(newItem);
        await NotificationService.scheduleWarrantyReminder(
          newItem.copyWith(id: newId),
          notifyDays,
        );
      } else {
        final updated = widget.existingItem!.copyWith(
          name: _nameController.text.trim(),
          shopName: _shopController.text.trim(),
          purchaseDate: _purchaseDate,
          warrantyMonths: finalWarrantyMonths,
          photoPath: _photoPath,
        );
        await DatabaseHelper.instance.updateItem(updated);
        await NotificationService.scheduleWarrantyReminder(updated, notifyDays);
      }

      await HapticFeedback.lightImpact();

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      await HapticFeedback.errorNotification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка при сохранении: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingItem != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Редактирование' : 'Новая гарантия'),
        centerTitle: true,
      ),
      body: _isSaving
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Секция фото с предпросмотром и подтверждением OCR
                    _buildPhotoSection(),
                    const SizedBox(height: 20),

                    // Поле ввода: Название товара
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Название товара *',
                        hintText: 'Например, Смартфон Galaxy S24',
                        prefixIcon: Icon(Icons.devices_other),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Введите название товара';
                        }
                        return null;
                      },
                    ),

                    // Блок чипов с найденными в чеке товарами
                    if (_productCandidates.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.list_alt, size: 16, color: Colors.black87),
                                const SizedBox(width: 6),
                                const Text(
                                  'Найденные товары:',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black87,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${_productCandidates.length}',
                                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _productCandidates.map((candidate) {
                                final isSelected = _nameController.text.trim() == candidate.trim();
                                return FilterChip(
                                  label: Text(
                                    candidate,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: isSelected ? Colors.white : Colors.black87,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                    ),
                                  ),
                                  selected: isSelected,
                                  selectedColor: Colors.teal.shade700,
                                  checkmarkColor: Colors.white,
                                  backgroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    side: BorderSide(
                                      color: isSelected ? Colors.teal.shade700 : Colors.grey.shade400,
                                    ),
                                  ),
                                  onSelected: (selected) {
                                    setState(() {
                                      _nameController.text = candidate;
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Поле ввода: Магазин
                    TextFormField(
                      controller: _shopController,
                      decoration: const InputDecoration(
                        labelText: 'Магазин / Продавец',
                        hintText: 'Например, DNS, М.Видео, Ozon',
                        prefixIcon: Icon(Icons.storefront_outlined),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Поле выбора: Дата покупки
                    InkWell(
                      onTap: _selectPurchaseDate,
                      borderRadius: BorderRadius.circular(4),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Дата покупки',
                          prefixIcon: Icon(Icons.calendar_today_outlined),
                          border: OutlineInputBorder(),
                        ),
                        child: Text(
                          _formatDate(_purchaseDate),
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Поле выбора: Срок гарантии
                    DropdownButtonFormField<int>(
                      key: ValueKey(_warrantyMonths),
                      initialValue: _warrantyMonths,
                      decoration: const InputDecoration(
                        labelText: 'Срок гарантии',
                        prefixIcon: Icon(Icons.verified_outlined),
                        border: OutlineInputBorder(),
                      ),
                      items: _warrantyOptions.map((opt) {
                        return DropdownMenuItem<int>(
                          value: opt['value'] as int,
                          child: Text(opt['label'] as String),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _warrantyMonths = val;
                            _isCustomWarranty = (val == -1);
                            _hasUserSelectedWarranty = true;
                          });
                        }
                      },
                    ),

                    // Дополнительное поле для ввода своего количества месяцев (1..120)
                    if (_isCustomWarranty) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _customWarrantyController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Срок гарантии (в месяцах) *',
                          hintText: 'От 1 до 120 месяцев',
                          prefixIcon: Icon(Icons.edit_calendar_outlined),
                          suffixText: 'мес.',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (!_isCustomWarranty) return null;
                          if (value == null || value.trim().isEmpty) {
                            return 'Введите количество месяцев гарантии';
                          }
                          final months = int.tryParse(value.trim());
                          if (months == null || months < 1 || months > 120) {
                            return 'Введите число от 1 до 120';
                          }
                          return null;
                        },
                      ),
                    ],
                    const SizedBox(height: 28),

                    // Кнопка сохранения
                    FilledButton.icon(
                      onPressed: (_isProcessingOcr || _isSaving) ? null : _saveItem,
                      icon: const Icon(Icons.check),
                      label: Text(
                        isEditing ? 'Сохранить изменения' : 'Добавить гарантию',
                        style: const TextStyle(fontSize: 16),
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  /// Виджет блока фото: предпросмотр, кнопки удаления и запуска OCR
  Widget _buildPhotoSection() {
    // 1. Идет распознавание OCR
    if (_isProcessingOcr) {
      return Container(
        height: 190,
        decoration: BoxDecoration(
          color: Colors.teal.shade50.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.teal.shade300, width: 2),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text(
              'Читаю чек...',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            SizedBox(height: 6),
            Text(
              'Распознаю текст (товары, магазин, дата, гарантия)...',
              style: TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ],
        ),
      );
    }

    final activePath = _selectedImagePath ?? _photoPath;

    // 2. Фото выбрано — показываем превью с кнопками
    if (activePath != null && File(activePath).existsSync()) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
          color: Colors.grey.shade50,
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Миниатюра предпросмотра фото
            Stack(
              alignment: Alignment.topRight,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    height: 160,
                    width: double.infinity,
                    color: Colors.black87,
                    child: Image.file(
                      File(activePath),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                // Кнопка удаления / сброса фото
                Padding(
                  padding: const EdgeInsets.all(6.0),
                  child: CircleAvatar(
                    backgroundColor: Colors.black54,
                    radius: 18,
                    child: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.white, size: 18),
                      tooltip: 'Удалить фото',
                      onPressed: (_isProcessingOcr || _isSaving) ? null : _removeSelectedImage,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Кнопки управления фото
            Row(
              children: [
                // Кнопка замены фото
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: (_isProcessingOcr || _isSaving) ? null : _showImageSourcePicker,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Заменить'),
                  ),
                ),
                const SizedBox(width: 8),

                // Кнопка подтверждения и запуска OCR
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _isOcrDone ? Colors.teal.shade700 : Theme.of(context).colorScheme.primary,
                    ),
                    onPressed: (_isProcessingOcr || _isSaving) ? null : _runOcrOnSelectedImage,
                    icon: Icon(_isOcrDone ? Icons.done_all : Icons.document_scanner_outlined, size: 18),
                    label: Text(_isOcrDone ? 'Распознать повторно' : 'Распознать'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // 3. Фото еще не выбрано — большая кнопка выбора
    return InkWell(
      onTap: (_isProcessingOcr || _isSaving) ? null : _showImageSourcePicker,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 150,
        decoration: BoxDecoration(
          color: Colors.teal.shade50.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.teal.shade300,
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.add_a_photo_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 8),
            const Text(
              'Прикрепить фото чека',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Камера или галерея • Автопоиск товаров, даты и гарантии',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}
