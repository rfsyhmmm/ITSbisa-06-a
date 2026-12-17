import 'package:flutter/material.dart';

import 'package:itsbisa/models/notification_item.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/notification_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

/// F18 Halaman notifikasi (dibuka dari ikon lonceng di Home).
///
/// Fitur: daftar notifikasi terbaru, penanda belum dibaca, filter
/// (Semua / Belum dibaca / Dana / Barang), klik notifikasi untuk membuka
/// halaman terkait, tandai semua dibaca, hapus satu notifikasi (tombol atau
/// geser), dan hapus semua.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    super.key,
    this.onLoad,
    this.onDelete,
    this.onDeleteAll,
    this.onMarkRead,
    this.onMarkAllRead,
    this.onOpenTarget,
  });

  /// Callback opsional untuk pengujian widget tanpa koneksi Supabase.
  final Future<List<NotificationItem>> Function()? onLoad;
  final Future<void> Function(String id)? onDelete;
  final Future<void> Function()? onDeleteAll;
  final Future<void> Function(String id)? onMarkRead;
  final Future<void> Function()? onMarkAllRead;

  /// Menggantikan navigasi saat notifikasi diklik (untuk pengujian).
  final Future<void> Function(NotificationTarget target)? onOpenTarget;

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
  NotificationFilter _filter = NotificationFilter.all;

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
    final target = item.target;
    if (target == null || !mounted || _busy) return;
    final opener = widget.onOpenTarget;
    if (opener != null) {
      await opener(target);
      return;
    }
    await _navigate(target);
  }

  /// Membuka halaman sesuai jenis notifikasi.
  Future<void> _navigate(NotificationTarget target) async {
    final nav = Navigator.of(context);
    final ref = target.referenceId ?? '';
    switch (target.kind) {
      case NotificationTargetKind.badges:
        await nav.pushNamed(AppRoutes.badges);
        return;
      case NotificationTargetKind.goodsOfferDetail:
        await nav.pushNamed(AppRoutes.goodsOfferDetail, arguments: ref);
        return;
      case NotificationTargetKind.campaignDetail:
      case NotificationTargetKind.ownerCampaign:
      case NotificationTargetKind.goodsOfferOwner:
        break;
    }

    setState(() => _busy = true);
    try {
      var campaignId = ref;
      if (target.kind == NotificationTargetKind.goodsOfferOwner) {
        campaignId = await NotificationService.fetchOfferCampaignId(ref) ?? '';
      }
      final campaign = campaignId.isEmpty
          ? null
          : await CampaignService.fetchCampaign(campaignId);
      if (!mounted) return;
      if (campaign == null) {
        showSnack(context, 'Kampanye tidak ditemukan atau sudah tidak tersedia.');
        return;
      }
      final route = switch (target.kind) {
        NotificationTargetKind.ownerCampaign =>
          campaign.isMoney ? AppRoutes.manageCampaign : AppRoutes.goodsManage,
        NotificationTargetKind.goodsOfferOwner => AppRoutes.goodsManage,
        _ => AppRoutes.campaignDetail,
      };
      setState(() => _busy = false);
      await nav.pushNamed(route, arguments: campaign);
    } catch (_) {
      if (mounted) showSnack(context, 'Gagal membuka halaman. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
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
          if (items != null && items.isNotEmpty) _buildFilterBar(items),
          Expanded(child: _buildBody(items)),
        ],
      ),
    );
  }

  Widget _buildFilterBar(List<NotificationItem> items) {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
        children: [
          for (final filter in NotificationFilter.values) ...[
            ChoiceChip(
              key: ValueKey('filter-${filter.name}'),
              label: Text(
                '${filter.label} (${items.where(filter.matches).length})',
              ),
              selected: _filter == filter,
              showCheckmark: false,
              selectedColor: AppColors.primary,
              backgroundColor: AppColors.surface,
              side: BorderSide(
                color: _filter == filter ? AppColors.primary : AppColors.border,
              ),
              labelStyle: TextStyle(
                fontSize: 13,
                color: _filter == filter ? Colors.white : AppColors.textPrimary,
                fontWeight: _filter == filter ? FontWeight.w600 : null,
              ),
              onSelected: (_) => setState(() => _filter = filter),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildBody(List<NotificationItem>? allItems) {
    final error = _error;
    final items = allItems?.where(_filter.matches).toList();
    if (items == null) {
      if (error != null) return ErrorRetry(error: error, onRetry: _load);
      return const Center(child: CircularProgressIndicator());
    }

    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            EmptyState(
              icon: Icons.notifications_none,
              message: (allItems?.isEmpty ?? true)
                  ? 'Belum ada notifikasi'
                  : 'Tidak ada notifikasi di kategori "${_filter.label}"',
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            timeAgo(item.createdAt),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        if (item.target != null)
                          const Text(
                            'Lihat detail ›',
                            style: TextStyle(
                              color: AppColors.primaryDark,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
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
