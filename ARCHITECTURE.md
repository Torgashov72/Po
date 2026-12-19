# Архитектура приложения «Гарантийка»

## Слои

1. **Presentation Layer (UI):**
   - `lib/screens/` — экраны приложения (`HomeScreen`, `AddItemScreen`, `ItemDetailsScreen`, `SettingsScreen`)
   - `lib/widgets/` — переиспользуемые виджеты (`ItemCard`)

2. **Business Logic Layer:**
   - `lib/services/image_picker_service.dart` — выбор фото с камеры или из галереи
   - `lib/services/image_compressor.dart` — сжатие фото до лимита 1 МБ перед отправкой
   - `lib/services/ocr_service.dart` — отправка изображения в OCR.space API и получение текста
   - `lib/services/text_normalizer.dart` — мягкая очистка пробелов и числовых последовательностей
   - `lib/services/receipt_parser.dart` — извлечение магазина, даты, суммы, срока гарантии и названий товаров
   - `lib/services/notification_service.dart` — планирование, отмена и перепланирование локальных уведомлений
   - `lib/services/file_service.dart` — сохранение и удаление локальных копий фото чеков

3. **Data Layer:**
   - `lib/database/database_helper.dart` — работа с локальной базой SQLite (CRUD)
   - `lib/models/item.dart` — модель товара и расчёт срока окончания гарантии (`expirationDate`, `daysRemaining`, `isExpired`)
   - `lib/models/parsed_receipt_data.dart` — модель результата парсинга чека

## Поток данных

1. Пользователь фотографирует чек или выбирает изображение из галереи (`ImagePickerService`)
2. Пользователь подтверждает превью и нажимает «Распознать»
3. `ImageCompressor` сжимает изображение до 1 МБ (JPEG)
4. `OcrService` отправляет изображение в OCR.space API (Engine 2, `rus`) и удаляет временный сжатый файл
5. `ReceiptParser` (с помощью `TextNormalizer`) извлекает структурированные данные и заполняет пустые поля формы
6. Пользователь проверяет/редактирует поля и сохраняет товар в SQLite через `DatabaseHelper`
7. `NotificationService` планирует локальное уведомление за N дней до `expirationDate`
