import 'package:flutter/material.dart';

import 'package:itsbisa/models/notification_item.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/notification_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

/// F18 Halaman notifikasi (dibuka dari ikon lonceng di Home).
///
/// Fitur: daftar notifikasi terbaru, penanda belum dibaca, tandai semua
/// dibaca, hapus satu notifikasi (tombol atau geser), dan hapus semua.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    super.key,
    this.onLoad,
    this.onDelete,
    this.onDeleteAll,
    this.onMarkRead,
    this.onMarkAllRead,
  });

  /// Callback opsional untuk pengujian widget tanpa koneksi Supabase.
  final Future<List<NotificationItem>> Function()? onLoad;
  final Future<void> Function(String id)? onDelete;
  final Future<void> Function()? onDeleteAll;
  final Future<void> Function(String id)? onMarkRead;
  final Future<void> Function()? onMarkAllRead;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage>
    with RefreshVisiblePage<NotificationsPage> {
  @override
  List<String> get refreshTables => const ['notifications'];

  @override
  Duration? get fallbackPollInterval => const Duration(seconds: 30);

  @override
  Future<void> refreshVisibleData() => _load();

  List<NotificationItem>? _items;
  Future<void>? _loadRequest;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() =>
      _loadRequest ??= Future<void>.microtask(_fetch).whenComplete(() {
        _loadRequest = null;
      });

  Future<void> _fetch() async {
    if (!mounted) return;
    setState(() => _error = null);
    try {
      final loader = widget.onLoad ?? NotificationService.fetchMine;
      final items = await loader();
      if (mounted) setState(() => _items = items);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  int get _unread => (_items ?? const []).where((n) => !n.isRead).length;

  Future<void> _open(NotificationItem item) async {
    if (!item.isRead) {
      _replace(item.copyWith(isRead: true));
      try {
        await (widget.onMarkRead ?? NotificationService.markRead)(item.id);
      } catch (_) {
        // Gagal menandai dibaca tidak perlu mengganggu pengguna.
      }
    }
    if (!mounted) return;
    if (item.category == NotificationCategory.badge) {
      Navigator.pushNamed(context, AppRoutes.badges);
    }
  }

  void _replace(NotificationItem updated) {
    final items = _items;
    if (items == null) return;
    setState(() {
      _items = [for (final n in items) n.id == updated.id ? updated : n];
    });
  }

  Future<void> _delete(NotificationItem item) async {
    final before = _items;
    setState(() => _items = before?.where((n) => n.id != item.id).toList());
    try {
      await (widget.onDelete ?? NotificationService.delete)(item.id);
      if (mounted) showSnack(context, 'Notifikasi dihapus');
    } catch (_) {
      if (!mounted) return;
      setState(() => _items = before);
      showSnack(context, 'Gagal menghapus notifikasi. Coba lagi.');
    }
  }

  Future<void> _markAllRead() async {
    final before = _items;
    setState(() {
      _items = before?.map((n) => n.copyWith(isRead: true)).toList();
    });
    try {
      await (widget.onMarkAllRead ?? NotificationService.markAllRead)();
    } catch (_) {
      if (!mounted) return;
      setState(() => _items = before);
      showSnack(context, 'Gagal menandai notifikasi. Coba lagi.');
    }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus semua notifikasi?'),
        content: const Text(
          'Semua notifikasi akan dihapus permanen dan tidak dapat dikembalikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Hapus Semua'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await (widget.onDeleteAll ?? NotificationService.deleteAll)();
      if (!mounted) return;
      setState(() => _items = const []);
      showSnack(context, 'Semua notifikasi dihapus');
    } catch (_) {
      if (mounted) showSnack(context, 'Gagal menghapus notifikasi. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final hasItems = items != null && items.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      appBar: AppBar(
        title: const Text('Notifikasi'),
        actions: [
          if (hasItems)
            PopupMenuButton<String>(
              tooltip: 'Opsi notifikasi',
              enabled: !_busy,
              onSelected: (value) {
                if (value == 'read') _markAllRead();
                if (value == 'delete') _deleteAll();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'read',
                  enabled: _unread > 0,
                  child: const Text('Tandai semua dibaca'),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    'Hapus semua',
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _buildBody(items)),
        ],
      ),
    );
  }

  Widget _buildBody(List<NotificationItem>? items) {
    final error = _error;
    if (items == null) {
      if (error != null) return ErrorRetry(error: error, onRetry: _load);
      return const Center(child: CircularProgressIndicator());
    }

    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 120),
            EmptyState(
              icon: Icons.notifications_none,
              message: 'Belum ada notifikasi',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        itemCount: items.length + (_unread > 0 ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (_unread > 0) {
            if (index == 0) {
              return Text(
                '$_unread notifikasi belum dibaca',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              );
            }
            index -= 1;
          }
          final item = items[index];
          return Dismissible(
            key: ValueKey('notif-${item.id}'),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: AppColors.danger,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.delete_outline, color: Colors.white),
            ),
            onDismissed: (_) => _delete(item),
            child: NotificationTile(
              item: item,
              onTap: () => _open(item),
              onDelete: () => _delete(item),
            ),
          );
        },
      ),
    );
  }
}

/// Kartu satu notifikasi.
class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.item,
    required this.onTap,
    required this.onDelete,
  });

  final NotificationItem item;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final (icon, color, background) = switch (item.category) {
      NotificationCategory.money => (
          Icons.volunteer_activism_outlined,
          AppColors.success,
          AppColors.successLight,
        ),
      NotificationCategory.goods => (
          Icons.inventory_2_outlined,
          AppColors.primaryDark,
          AppColors.primaryLight,
        ),
      NotificationCategory.badge => (
          Icons.military_tech_outlined,
          AppColors.warning,
          AppColors.warningLight,
        ),
      NotificationCategory.warning => (
          Icons.error_outline,
          AppColors.danger,
          AppColors.dangerLight,
        ),
      NotificationCategory.info => (
          Icons.notifications_none,
          AppColors.navy,
          AppColors.background,
        ),
    };

    return Material(
      color: item.isRead ? AppColors.surface : const Color(0xFFF0FBFD),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: item.isRead ? AppColors.border : AppColors.primary,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: background,
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: TextStyle(
                              fontWeight: item.isRead
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (!item.isRead)
                          Container(
                            key: const ValueKey('unread-dot'),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.danger,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.message,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      timeAgo(item.createdAt),
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Hapus notifikasi',
                icon: const Icon(
                  Icons.delete_outline,
                  color: AppColors.textSecondary,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
