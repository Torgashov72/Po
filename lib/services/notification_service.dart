import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/item.dart';

/// Сервис локальных уведомлений о скором окончании срока гарантии.
class NotificationService {
  static const String prefNotifyDaysKey = 'notify_days_before';
  static const int defaultNotifyDays = 14;

  static const String _channelId = 'warranty_reminders';
  static const String _channelName = 'Напоминания о гарантии';
  static const String _channelDescription =
      'Уведомления о скором истечении гарантийного срока на товары';

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;
  static void Function(int itemId)? _onSelectNotification;
  static int? _pendingLaunchItemId;

  /// Возвращает текущее количество дней до уведомления из настроек (по умолчанию 14).
  static Future<int> getConfiguredNotifyDays() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(prefNotifyDaysKey) ?? defaultNotifyDays;
  }

  /// Инициализирует плагин уведомлений, часовые пояса, канал Android и запрашивает разрешения.
  static Future<void> init({
    void Function(int itemId)? onSelectNotification,
  }) async {
    _onSelectNotification = onSelectNotification;
    if (_isInitialized) return;

    tzdata.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        final itemId = int.tryParse(response.payload ?? '');
        if (itemId != null) {
          _onSelectNotification?.call(itemId);
        }
      },
    );

    // Проверяем, не было ли приложение запущено нажатием на уведомление
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
      final payload = launchDetails.notificationResponse?.payload;
      final itemId = int.tryParse(payload ?? '');
      if (itemId != null) {
        _pendingLaunchItemId = itemId;
      }
    }

    // Создаём канал уведомлений со звуком и вибрацией и запрашиваем разрешение на Android 13+
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      const channel = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      );
      await androidPlugin.createNotificationChannel(channel);
      await androidPlugin.requestNotificationsPermission();
    }

    _isInitialized = true;
    debugPrint('NotificationService: инициализация завершена');
  }

  /// Возвращает ID товара, если приложение было открыто кликом по уведомлению при холодном старте.
  static int? consumeInitialNotificationItemId() {
    final id = _pendingLaunchItemId;
    _pendingLaunchItemId = null;
    return id;
  }

  /// Вычисляет дату и время напоминания: `expirationDate - daysBefore дней` в 10:00.
  /// Возвращает `null`, если расчётная дата уже в прошлом.
  @visibleForTesting
  static DateTime? calculateReminderDate(
    Item item,
    int daysBefore, {
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final target = item.expirationDate.subtract(Duration(days: daysBefore));
    final scheduledLocal = DateTime(target.year, target.month, target.day, 10, 0);

    if (!scheduledLocal.isAfter(currentTime)) {
      return null;
    }
    return scheduledLocal;
  }

  static NotificationDetails _buildNotificationDetails() {
    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      icon: '@mipmap/ic_launcher',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 250, 150, 250]),
    );

    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    return NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );
  }

  /// Планирует локальное уведомление для товара [item] за [daysBefore] дней до конца гарантии.
  static Future<void> scheduleWarrantyReminder(Item item, int daysBefore) async {
    final itemId = item.id;
    if (itemId == null) return;

    if (item.isArchived) {
      await cancelNotification(itemId);
      return;
    }

    final scheduledLocal = calculateReminderDate(item, daysBefore);
    if (scheduledLocal == null) {
      debugPrint(
        'NotificationService: дата уведомления для "${item.name}" в прошлом, отмена планирования',
      );
      await cancelNotification(itemId);
      return;
    }

    if (!_isInitialized) {
      await init(onSelectNotification: _onSelectNotification);
    }

    try {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final canExact = await androidPlugin?.canScheduleExactNotifications() ?? false;
      final scheduleMode = canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;

      final tzDateTime = tz.TZDateTime.from(scheduledLocal.toUtc(), tz.UTC);

      await _plugin.zonedSchedule(
        itemId,
        'Гарантия скоро закончится',
        'Гарантия на ${item.name} заканчивается через $daysBefore дней',
        tzDateTime,
        _buildNotificationDetails(),
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: '$itemId',
      );

      debugPrint(
        'NotificationService: запланировано для "${item.name}" (id=$itemId) на $scheduledLocal',
      );
    } catch (e) {
      debugPrint('NotificationService: ошибка планирования уведомления для id=$itemId: $e');
    }
  }

  /// Показывает тестовое уведомление (удобно для проверки и демонстрации на защите).
  static Future<void> showTestNotification({Item? sampleItem}) async {
    if (!_isInitialized) {
      await init(onSelectNotification: _onSelectNotification);
    }

    const title = 'Гарантия скоро закончится';
    final body = sampleItem != null
        ? 'Гарантия на ${sampleItem.name} заканчивается через 14 дней'
        : 'Тестовое напоминание: уведомления о гарантии работают!';
    final payload = sampleItem?.id?.toString();

    await _plugin.show(
      sampleItem?.id ?? 999999,
      title,
      body,
      _buildNotificationDetails(),
      payload: payload,
    );
  }

  /// Отменяет запланированное уведомление для товара с ID [itemId].
  static Future<void> cancelNotification(int itemId) async {
    try {
      await _plugin.cancel(itemId);
      debugPrint('NotificationService: отменено уведомление id=$itemId');
    } catch (e) {
      debugPrint('NotificationService: ошибка отмены id=$itemId: $e');
    }
  }

  /// Перепланирует уведомления для всех активных товаров с учётом текущей настройки дней.
  static Future<void> rescheduleAllNotifications(List<Item> items) async {
    try {
      if (!_isInitialized) {
        await init(onSelectNotification: _onSelectNotification);
      }

      await _plugin.cancelAll();
      final daysBefore = await getConfiguredNotifyDays();

      for (final item in items) {
        if (!item.isArchived && item.id != null) {
          await scheduleWarrantyReminder(item, daysBefore);
        }
      }
      debugPrint(
        'NotificationService: перепланировано уведомлений для ${items.where((i) => !i.isArchived).length} активных товаров (за $daysBefore дн.)',
      );
    } catch (e) {
      debugPrint('NotificationService: ошибка при перепланировании: $e');
    }
  }
}
