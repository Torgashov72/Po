import 'package:flutter/material.dart';
import '../database/database_helper.dart';
import '../models/item.dart';
import '../widgets/item_card.dart';

/// Главный экран приложения «Гарантийка».
/// Отображает счётчик в AppBar, карточку статистики, список активных гарантий и пустое состояние.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Item> _items = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  /// Загрузка актуального списка активных (неархивированных) товаров из SQLite
  Future<void> _loadItems() async {
    if (mounted) {
      setState(() {
        _isLoading = _items.isEmpty;
        _errorMessage = null;
      });
    }

    try {
      final loaded = await DatabaseHelper.instance.getAllItems(includeArchived: false);
      if (mounted) {
        setState(() {
          _items = loaded;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  /// Переход на экран создания новой гарантии
  Future<void> _openAddItemScreen() async {
    final result = await Navigator.pushNamed(context, '/add');
    if (result == true) {
      await _loadItems();
    }
  }

  /// Переход на экран деталей выбранного товара
  Future<void> _openItemDetailsScreen(int itemId) async {
    final result = await Navigator.pushNamed(
      context,
      '/details',
      arguments: itemId,
    );
    if (result == true) {
      await _loadItems();
    }
  }

  /// Переход в настройки
  Future<void> _openSettings() async {
    await Navigator.pushNamed(context, '/settings');
    await _loadItems();
  }

  /// Виджет карточки статистики (всего, истекают скоро < 30 дн., просрочено)
  Widget _buildStatsCard(List<Item> items) {
    final total = items.length;
    final expiringSoon = items
        .where((item) => !item.isExpired && item.daysRemaining < 30)
        .length;
    final expired = items.where((item) => item.isExpired).length;

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatRow(
              icon: Icons.inventory_2_outlined,
              color: Theme.of(context).colorScheme.primary,
              label: 'Всего товаров: $total',
            ),
            const SizedBox(height: 8),
            _buildStatRow(
              icon: Icons.schedule_outlined,
              color: Colors.orange.shade700,
              label: 'Гарантия истекает скоро: $expiringSoon',
            ),
            const SizedBox(height: 8),
            _buildStatRow(
              icon: Icons.event_busy_outlined,
              color: Colors.red.shade700,
              label: 'Просрочено: $expired',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatRow({
    required IconData icon,
    required Color color,
    required String label,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text(
                'Ошибка при загрузке данных:\n$_errorMessage',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadItems,
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight,
              ),
              child: const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.receipt_long,
                        size: 88,
                        color: Colors.grey,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Добавьте первый товар',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Нажмите + чтобы добавить чек',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.grey,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 84),
      itemCount: _items.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _buildStatsCard(_items);
        }
        final item = _items[index - 1];
        return ItemCard(
          item: item,
          onTap: () {
            if (item.id != null) {
              _openItemDetailsScreen(item.id!);
            }
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Мои гарантии'),
            Text(
              'Всего: ${_items.length}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade700,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Настройки',
            onPressed: _openSettings,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadItems,
        child: _buildBody(),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isLoading ? null : _openAddItemScreen,
        icon: const Icon(Icons.add),
        label: const Text('Чек'),
      ),
    );
  }
}
