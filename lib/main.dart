import 'package:flutter/material.dart';
import 'database/database_helper.dart';
import 'models/item.dart';
import 'screens/add_item_screen.dart';
import 'screens/home_screen.dart';
import 'screens/item_details_screen.dart';
import 'screens/settings_screen.dart';
import 'services/notification_service.dart';

/// Глобальный ключ навигатора для перехода на экран деталей при нажатии на уведомление.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void _openItemDetailsFromNotification(int itemId) {
  appNavigatorKey.currentState?.pushNamed('/details', arguments: itemId);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Инициализация локальных уведомлений и перепланирование напоминаний для всех товаров
  try {
    await NotificationService.init(
      onSelectNotification: _openItemDetailsFromNotification,
    );
    final items = await DatabaseHelper.instance.getAllItems(includeArchived: false);
    await NotificationService.rescheduleAllNotifications(items);
  } catch (e) {
    debugPrint('Ошибка инициализации уведомлений при старте: $e');
  }

  runApp(const GarantiykaApp());
}

/// Корневой виджет приложения «Гарантийка»
class GarantiykaApp extends StatefulWidget {
  const GarantiykaApp({super.key});

  @override
  State<GarantiykaApp> createState() => _GarantiykaAppState();
}

class _GarantiykaAppState extends State<GarantiykaApp> {
  @override
  void initState() {
    super.initState();
    // Если приложение запущено нажатием на уведомление — переходим к деталям товара после первого кадра
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final initialItemId = NotificationService.consumeInitialNotificationItemId();
      if (initialItemId != null) {
        _openItemDetailsFromNotification(initialItemId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'Гарантийка',
      debugShowCheckedModeBanner: false,

      // Настройка темы Material 3 с приятным изумрудно-бирюзовым акцентом
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F766E), // Насыщенный бирюзовый (Teal-700)
          brightness: Brightness.light,
        ),
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 0,
        ),
        cardTheme: const CardThemeData(
          elevation: 1,
          margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
      ),

      // Базовая навигация
      initialRoute: '/',
      routes: {
        '/': (context) => const HomeScreen(),
        '/settings': (context) => const SettingsScreen(),
      },
      // Динамическая генерация маршрута для поддержки аргументов (ID товара, редактируемый Item)
      onGenerateRoute: (settings) {
        if (settings.name == '/add') {
          final item = settings.arguments as Item?;
          return MaterialPageRoute(
            builder: (context) => AddItemScreen(existingItem: item),
            settings: settings,
          );
        }
        if (settings.name == '/details') {
          final itemId = settings.arguments as int?;
          return MaterialPageRoute(
            builder: (context) => ItemDetailsScreen(itemId: itemId),
            settings: settings,
          );
        }
        return null;
      },
    );
  }
}
