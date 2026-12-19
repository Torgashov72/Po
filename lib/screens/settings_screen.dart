import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/database_helper.dart';
import '../services/notification_service.dart';

/// Экран настроек приложения.
/// Позволяет настроить период уведомления, проверить уведомления и экспортировать данные в JSON.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _notifyDays = NotificationService.defaultNotifyDays;
  bool _isLoading = true;
  bool _isUpdatingNotifications = false;
  bool _isExporting = false;

  final List<int> _daysOptions = [3, 7, 14, 30];

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  /// Загрузка сохранённых настроек из SharedPreferences
  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _notifyDays = prefs.getInt(NotificationService.prefNotifyDaysKey) ??
          NotificationService.defaultNotifyDays;
      _isLoading = false;
    });
  }

  /// Сохранение выбранного периода уведомлений и перепланирование напоминаний
  Future<void> _saveNotifyDays(int days) async {
    if (_isUpdatingNotifications) return;

    setState(() {
      _isUpdatingNotifications = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(NotificationService.prefNotifyDaysKey, days);

      final items = await DatabaseHelper.instance.getAllItems(includeArchived: false);
      await NotificationService.rescheduleAllNotifications(items);

      await HapticFeedback.lightImpact();

      if (mounted) {
        setState(() {
          _notifyDays = days;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Уведомления обновлены: за $days дн. до окончания гарантии'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      await HapticFeedback.errorNotification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка обновления уведомлений: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingNotifications = false;
        });
      }
    }
  }

  /// Отправка тестового уведомления для проверки/демонстрации
  Future<void> _sendTestNotification() async {
    try {
      final items = await DatabaseHelper.instance.getAllItems(includeArchived: false);
      await NotificationService.showTestNotification(
        sampleItem: items.isNotEmpty ? items.first : null,
      );
      await HapticFeedback.lightImpact();
    } catch (e) {
      await HapticFeedback.errorNotification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Не удалось показать уведомление: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Определяет директорию для сохранения garantiyka_export.json (Downloads или документы приложения)
  Future<File> _saveJsonExportFile(String jsonString) async {
    const fileName = 'garantiyka_export.json';

    if (Platform.isAndroid) {
      final publicDownloads = Directory('/storage/emulated/0/Download');
      if (await publicDownloads.exists()) {
        try {
          final file = File(p.join(publicDownloads.path, fileName));
          await file.writeAsString(jsonString);
          return file;
        } catch (_) {
          // Если нет доступа к публичной папке Downloads (Scoped Storage), используем fallback ниже
        }
      }
    }

    final downloadsDir = await getDownloadsDirectory();
    if (downloadsDir != null) {
      final file = File(p.join(downloadsDir.path, fileName));
      await file.writeAsString(jsonString);
      return file;
    }

    final docsDir = await getApplicationDocumentsDirectory();
    final file = File(p.join(docsDir.path, fileName));
    await file.writeAsString(jsonString);
    return file;
  }

  /// Экспорт всех данных из SQLite в файл garantiyka_export.json и показ результата
  Future<void> _exportData() async {
    if (_isExporting) return;
    setState(() {
      _isExporting = true;
    });

    try {
      final items = await DatabaseHelper.instance.getAllItems(includeArchived: true);
      final listMaps = items.map((e) => e.toMap()).toList();
      final jsonString = const JsonEncoder.withIndent('  ').convert({
        'app': 'Гарантийка',
        'exportDate': DateTime.now().toIso8601String(),
        'itemsCount': listMaps.length,
        'items': listMaps,
      });

      final exportedFile = await _saveJsonExportFile(jsonString);
      await HapticFeedback.lightImpact();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Данные экспортированы'),
          duration: Duration(seconds: 2),
        ),
      );

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Экспорт данных (${items.length} шт.)'),
          content: SizedBox(
            width: double.maxFinite,
            height: 300,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Файл сохранён:\n${exportedFile.path}',
                  style: TextStyle(fontSize: 12, color: Colors.teal.shade800),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: SingleChildScrollView(
                    child: SelectableText(
                      jsonString,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.copy),
              label: const Text('Скопировать JSON'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: jsonString));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Данные скопированы в буфер обмена!'),
                  ),
                );
              },
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Закрыть'),
            ),
          ],
        ),
      );
    } catch (e) {
      await HapticFeedback.errorNotification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка экспорта: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Настройки'),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                // Секция: Уведомления
                const Text(
                  'Уведомления о сроках',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.notifications_active_outlined, color: Colors.teal),
                        title: const Text('За сколько дней уведомлять'),
                        subtitle: const Text('Напоминание до окончания срока гарантии'),
                        trailing: _isUpdatingNotifications
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : DropdownButton<int>(
                                value: _notifyDays,
                                underline: const SizedBox(),
                                items: _daysOptions.map((days) {
                                  return DropdownMenuItem<int>(
                                    value: days,
                                    child: Text('$days дн.'),
                                  );
                                }).toList(),
                                onChanged: _isUpdatingNotifications
                                    ? null
                                    : (val) {
                                        if (val != null) {
                                          _saveNotifyDays(val);
                                        }
                                      },
                              ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.notifications_none, color: Colors.teal),
                        title: const Text('Тестовое уведомление'),
                        subtitle: const Text('Проверить отображение напоминания сейчас'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _isUpdatingNotifications ? null : _sendTestNotification,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Секция: Экспорт данных
                const Text(
                  'Данные и резервные копии',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.download_outlined, color: Colors.teal),
                    title: const Text('Экспорт данных'),
                    subtitle: const Text('Сохранить все гарантии в garantiyka_export.json'),
                    trailing: _isExporting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: _isExporting ? null : _exportData,
                  ),
                ),
                const SizedBox(height: 24),

                // О приложении
                const Text(
                  'О приложении',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                const Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Гарантийка (Warranty Tracker)',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Версия 1.0.0\nВсе данные и фото чеков хранятся локально на вашем смартфоне.',
                          style: TextStyle(fontSize: 13, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
