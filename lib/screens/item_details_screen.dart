import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_view/photo_view.dart';
import '../database/database_helper.dart';
import '../models/item.dart';
import '../services/file_service.dart';
import '../services/notification_service.dart';
import 'add_item_screen.dart';

/// Экран детального просмотра товара, чека и статуса гарантии.
class ItemDetailsScreen extends StatefulWidget {
  final int? itemId;

  const ItemDetailsScreen({
    super.key,
    this.itemId,
  });

  @override
  State<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

class _ItemDetailsScreenState extends State<ItemDetailsScreen> {
  late Future<Item?> _itemFuture;
  final _fileService = FileService();
  bool _isActionInProgress = false;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    _loadItem();
  }

  void _loadItem() {
    if (widget.itemId != null) {
      setState(() {
        _itemFuture = DatabaseHelper.instance.getItem(widget.itemId!);
      });
    }
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year.toString();
    return '$day.$month.$year';
  }

  Color _getStatusColor(Item item) {
    if (item.isExpired) {
      return Colors.grey;
    }
    final days = item.daysRemaining;
    if (days > 30) {
      return const Color(0xFF2E7D32);
    } else if (days >= 7) {
      return const Color(0xFFF57C00);
    } else {
      return const Color(0xFFD32F2F);
    }
  }

  String _getStatusText(Item item) {
    if (item.isExpired) {
      final daysAgo = item.daysRemaining.abs();
      return daysAgo == 0 ? 'Гарантия истекла сегодня' : 'Гарантия истекла $daysAgo дн. назад';
    }
    final days = item.daysRemaining;
    if (days == 0) {
      return 'Гарантия истекает сегодня!';
    }
    return 'До окончания: $days дн.';
  }

  /// Переход к редактированию товара
  Future<void> _editItem(Item item) async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => AddItemScreen(existingItem: item),
      ),
    );

    if (updated == true) {
      _hasChanges = true;
      _loadItem();
    }
  }

  /// Переключение статуса архивации с отменой/перепланированием уведомления
  Future<void> _toggleArchive(Item item) async {
    if (_isActionInProgress) return;
    setState(() {
      _isActionInProgress = true;
    });

    try {
      final updatedItem = item.copyWith(isArchived: !item.isArchived);
      await DatabaseHelper.instance.updateItem(updatedItem);

      if (updatedItem.id != null) {
        if (updatedItem.isArchived) {
          await NotificationService.cancelNotification(updatedItem.id!);
        } else {
          final daysBefore = await NotificationService.getConfiguredNotifyDays();
          await NotificationService.scheduleWarrantyReminder(updatedItem, daysBefore);
        }
      }

      await HapticFeedback.lightImpact();

      if (mounted) {
        _hasChanges = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              updatedItem.isArchived
                  ? 'Товар перемещен в архив'
                  : 'Товар возвращен из архива',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        _loadItem();
      }
    } catch (e) {
      await HapticFeedback.errorNotification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка обновления статуса: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isActionInProgress = false;
        });
      }
    }
  }

  /// Открытие фото чека в полноэкранном режиме с поддержкой жестов и зума
  void _openFullScreenPhoto(File file, String title) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FullScreenPhotoScreen(
          imageFile: file,
          title: title,
        ),
      ),
    );
  }

  /// Диалог подтверждения и удаление товара вместе с фото и уведомлением
  Future<void> _confirmDelete(Item item) async {
    if (_isActionInProgress) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить товар?'),
        content: const Text('Вы уверены? Это действие нельзя отменить.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirmed == true && item.id != null) {
      setState(() {
        _isActionInProgress = true;
      });
      try {
        await NotificationService.cancelNotification(item.id!);
        await _fileService.deleteReceiptImage(item.photoPath);
        await DatabaseHelper.instance.deleteItem(item.id!);
        await HapticFeedback.lightImpact();

        if (mounted) {
          Navigator.pop(context, true);
        }
      } catch (e) {
        await HapticFeedback.errorNotification();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Ошибка удаления: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            _isActionInProgress = false;
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Детали товара')),
        body: const Center(child: Text('Товар не указан')),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          Navigator.pop(context, _hasChanges);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Информация о чеке'),
          centerTitle: true,
        ),
      body: FutureBuilder<Item?>(
        future: _itemFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError || !snapshot.hasData || snapshot.data == null) {
            return const Center(
              child: Text('Товар не найден или был удален.'),
            );
          }

          final item = snapshot.data!;
          final statusColor = _getStatusColor(item);
          final file = File(item.photoPath);
          final bool photoExists = file.existsSync();

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Блок просмотра фото с PhotoView
                Container(
                  height: 320,
                  color: Colors.black,
                  child: photoExists
                      ? Stack(
                          children: [
                            // Интерактивный просмотр с двойным тапом и pinch-to-zoom
                            ClipRect(
                              child: PhotoView(
                                imageProvider: FileImage(file),
                                minScale: PhotoViewComputedScale.contained,
                                maxScale: PhotoViewComputedScale.covered * 3.0,
                                initialScale: PhotoViewComputedScale.contained,
                                backgroundDecoration: const BoxDecoration(
                                  color: Colors.black,
                                ),
                                errorBuilder: (ctx, _, __) => const Center(
                                  child: Text(
                                    'Ошибка отображения фото',
                                    style: TextStyle(color: Colors.white70),
                                  ),
                                ),
                              ),
                            ),

                            // Кнопка перехода в полный экран
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Material(
                                color: Colors.black54,
                                shape: const CircleBorder(),
                                child: IconButton(
                                  icon: const Icon(Icons.fullscreen, color: Colors.white),
                                  tooltip: 'На весь экран',
                                  onPressed: () => _openFullScreenPhoto(file, item.name),
                                ),
                              ),
                            ),
                          ],
                        )
                      : const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.broken_image, size: 64, color: Colors.white54),
                              SizedBox(height: 8),
                              Text(
                                'Файл фото чека отсутствует',
                                style: TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                ),

                // Подсказка под фото
                Container(
                  color: Colors.black.withValues(alpha: 0.04),
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.touch_app_outlined, size: 14, color: Colors.grey),
                      const SizedBox(width: 6),
                      Text(
                        photoExists
                            ? 'Двойной тап или pinch-to-zoom для зума • Кнопка [⛶] для полного экрана'
                            : 'Фото недоступно',
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Название товара
                      Text(
                        item.name,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),

                      // Название магазина
                      Text(
                        item.shopName.isNotEmpty ? item.shopName : 'Магазин не указан',
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Карточка статуса гарантии
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.timer_outlined, color: statusColor, size: 28),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _getStatusText(item),
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: statusColor,
                                    ),
                                  ),
                                  Text(
                                    'Гарантия до: ${_formatDate(item.expirationDate)}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Colors.grey.shade800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Список характеристик
                      _buildInfoTile(
                        icon: Icons.calendar_today_outlined,
                        title: 'Дата покупки',
                        value: _formatDate(item.purchaseDate),
                      ),
                      const Divider(height: 1),
                      _buildInfoTile(
                        icon: Icons.verified_outlined,
                        title: 'Срок гарантии',
                        value: '${item.warrantyMonths} мес.',
                      ),
                      const Divider(height: 1),
                      _buildInfoTile(
                        icon: Icons.event_available_outlined,
                        title: 'Дата окончания',
                        value: _formatDate(item.expirationDate),
                      ),
                      const Divider(height: 1),
                      _buildInfoTile(
                        icon: Icons.archive_outlined,
                        title: 'Статус записи',
                        value: item.isArchived ? 'В архиве' : 'Активный',
                      ),
                      const SizedBox(height: 32),

                      // Блок действий: Редактировать, В архив, Удалить
                      if (_isActionInProgress)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isActionInProgress ? null : () => _editItem(item),
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Изменить'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isActionInProgress ? null : () => _toggleArchive(item),
                              icon: Icon(
                                item.isArchived
                                    ? Icons.unarchive_outlined
                                    : Icons.archive_outlined,
                              ),
                              label: Text(
                                item.isArchived ? 'Из архива' : 'В архив',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          onPressed: _isActionInProgress ? null : () => _confirmDelete(item),
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          label: const Text(
                            'Удалить чек и товар',
                            style: TextStyle(color: Colors.red),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
      ),
    );
  }

  Widget _buildInfoTile({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12.0),
      child: Row(
        children: [
          Icon(icon, size: 22, color: Colors.teal),
          const SizedBox(width: 12),
          Text(
            title,
            style: const TextStyle(fontSize: 15, color: Colors.black87),
          ),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Отдельный экран полноразмерного просмотра чека с черным фоном и PhotoView
class FullScreenPhotoScreen extends StatelessWidget {
  final File imageFile;
  final String title;

  const FullScreenPhotoScreen({
    super.key,
    required this.imageFile,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          title,
          style: const TextStyle(fontSize: 16),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: PhotoView(
        imageProvider: FileImage(imageFile),
        minScale: PhotoViewComputedScale.contained,
        maxScale: PhotoViewComputedScale.covered * 4.0,
        initialScale: PhotoViewComputedScale.contained,
        backgroundDecoration: const BoxDecoration(color: Colors.black),
      ),
    );
  }
}
