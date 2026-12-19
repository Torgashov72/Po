# Гарантийка (Warranty Tracker)

Мобильное приложение на Flutter для хранения фотографий чеков и отслеживания гарантийных сроков на покупки. Создано как учебный проект без привязки к сторонним облачным базам — все чеки и записи хранятся локально на устройстве.

## 1. Описание проекта

«Гарантийка» помогает не терять бумажные чеки и вовремя узнавать о приближении конца гарантийного срока:
- пользователь фотографирует чек или выбирает снимок из галереи;
- приложение сжимает изображение, отправляет его в OCR.space и автоматически извлекает данные чека;
- запись сохраняется в локальную SQLite-базу, а система планирует локальное push-уведомление до истечения гарантии.

## 2. Стек технологий

- **Flutter** — кроссплатформенная разработка интерфейса (Material 3)
- **SQLite (`sqflite`)** — локальная база данных на устройстве
- **OCR.space API (`http` + `flutter_image_compress`)** — облачное распознавание текста с чеков (Engine 2, `rus`) с предварительным сжатием до 1 МБ
- **`flutter_local_notifications` + `timezone`** — локальные напоминания о скором окончании гарантии
- **`shared_preferences` / `photo_view` / `image_picker` / `path_provider`** — настройки, просмотр фото с зумом, камера/галерея и файловое хранилище

## 3. Архитектура

Проект построен по **слоистой архитектуре** (Presentation, Business Logic, Data):

```text
lib/
├── config/       # Конфигурация API-ключей (api_keys.dart в .gitignore)
├── models/       # Data Layer: модели Item и ParsedReceiptData
├── database/     # Data Layer: DatabaseHelper (SQLite CRUD)
├── services/     # Business Logic Layer:
│                 #   ocr_service.dart, image_compressor.dart,
│                 #   receipt_parser.dart, text_normalizer.dart,
│                 #   notification_service.dart, file_service.dart,
│                 #   image_picker_service.dart
├── screens/      # Presentation Layer: HomeScreen, AddItemScreen,
│                 #   ItemDetailsScreen, SettingsScreen
└── widgets/      # Presentation Layer: ItemCard
```

## 4. Как запустить

1. Установите зависимости:
   ```bash
   flutter pub get
   ```
2. Создайте `lib/config/api_keys.dart` на основе `lib/config/api_keys.example.dart` и укажите бесплатный API-ключ OCR.space (получается на [ocr.space/ocrapi/freekey](https://ocr.space/ocrapi/freekey)):
   ```dart
   const String apiKey = 'ВАШ_КЛЮЧ_OCR_SPACE';
   ```
3. Запустите приложение на подключённом смартфоне или эмуляторе:
   ```bash
   flutter run
   ```

## 5. Основные функции

- **Распознавание чеков через OCR:** сжатие фото до 1 МБ (`ImageCompressor`) и распознавание текста на русском через OCR.space API (`OcrService`).
- **Автоматический разбор чека (`ReceiptParser`):** извлечение магазина, даты покупки (с защитой от будущих дат), итоговой суммы, срока гарантии (включая 18 месяцев и произвольный ввод) и кандидатов названий товаров.
- **Локальные уведомления:** планирование напоминаний за 3, 7, 14 или 30 дней до окончания гарантии, отмена при архивации/удалении и переход к карточке товара по нажатию.
- **Статистика и экспорт:** сводка активных/истекающих/просроченных гарантий на главном экране и экспорт всей базы в `garantiyka_export.json`.

## 6. Скриншоты

Папка для презентационных скриншотов: [`assets/screenshots/`](assets/screenshots/README.md).

1. `assets/screenshots/01_home.png` — Главный экран со статистикой и списком товаров
2. `assets/screenshots/02_add_ocr.png` — Экран добавления товара с фото чека и распознанными данными
3. `assets/screenshots/03_details_zoom.png` — Экран деталей товара с зумом фото чека
4. `assets/screenshots/04_settings.png` — Экран настроек с выбором периода уведомлений и экспортом данных

## Лицензия

MIT
