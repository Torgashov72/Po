import 'dart:io';
import 'package:flutter/material.dart';
import '../models/item.dart';

/// Виджет карточки товара для отображения в списке на главном экране.
class ItemCard extends StatelessWidget {
  final Item item;
  final VoidCallback? onTap;

  const ItemCard({
    super.key,
    required this.item,
    this.onTap,
  });

  /// Форматирование даты в привычный вид ДД.ММ.ГГГГ
  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year.toString();
    return '$day.$month.$year';
  }

  /// Определение цвета индикатора срока гарантии:
  /// - Зеленый: осталось > 30 дней
  /// - Желтый/оранжевый: осталось от 7 до 30 дней
  /// - Красный: осталось < 7 дней (и еще не истекла)
  /// - Серый: гарантия уже истекла
  Color _getStatusColor() {
    if (item.isExpired) {
      return Colors.grey;
    }
    final days = item.daysRemaining;
    if (days > 30) {
      return const Color(0xFF2E7D32); // Зеленый
    } else if (days >= 7) {
      return const Color(0xFFF57C00); // Оранжевый/желтый
    } else {
      return const Color(0xFFD32F2F); // Красный
    }
  }

  /// Текстовое описание статуса гарантии
  String _getStatusText() {
    if (item.isExpired) {
      final daysAgo = item.daysRemaining.abs();
      return daysAgo == 0 ? 'Истекла сегодня' : 'Истекла ($daysAgo дн. назад)';
    }
    final days = item.daysRemaining;
    if (days == 0) {
      return 'Истекает сегодня!';
    }
    return 'Осталось: $days дн.';
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _getStatusColor();
    final file = File(item.photoPath);
    final bool hasValidPhoto = file.existsSync();

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: statusColor.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Цветная полоса-индикатор статуса слева
              Container(
                width: 6,
                color: statusColor,
              ),

              // Миниатюра фото чека
              Container(
                width: 72,
                color: Colors.grey.shade100,
                child: hasValidPhoto
                    ? Image.file(
                        file,
                        fit: BoxFit.cover,
                        errorBuilder: (ctx, _, __) => const Icon(
                          Icons.receipt_long,
                          color: Colors.grey,
                        ),
                      )
                    : const Icon(
                        Icons.receipt_long,
                        color: Colors.grey,
                        size: 32,
                      ),
              ),

              // Основная текстовая информация
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Название товара (крупно)
                      Text(
                        item.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),

                      // Название магазина (серым)
                      Text(
                        item.shopName.isNotEmpty ? item.shopName : 'Магазин не указан',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),

                      // Нижняя строка: Дата покупки и статус гарантии
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Куплен: ${_formatDate(item.purchaseDate)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _getStatusText(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
