import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/notification_service.dart';
import 'package:itsbisa/theme/app_colors.dart';

/// Ikon lonceng di Home dengan titik merah jika ada notifikasi belum dibaca.
class NotificationBellButton extends StatefulWidget {
  const NotificationBellButton({super.key, this.onLoadUnread});

  /// Callback opsional untuk pengujian widget tanpa koneksi Supabase.
  final Future<int> Function()? onLoadUnread;

  @override
  State<NotificationBellButton> createState() => _NotificationBellButtonState();
}

class _NotificationBellButtonState extends State<NotificationBellButton> {
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final count =
          await (widget.onLoadUnread ?? NotificationService.unreadCount)();
      if (mounted) setState(() => _unread = count);
    } catch (_) {
      // Lonceng tetap tampil walau jumlah belum terbaca gagal dimuat.
    }
  }

  Future<void> _open() async {
    await Navigator.pushNamed(context, AppRoutes.notifications);
    // Perbarui titik merah setelah kembali dari halaman notifikasi.
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _unread > 0 ? 'Notifikasi ($_unread belum dibaca)' : 'Notifikasi',
      constraints: const BoxConstraints.tightFor(width: 36, height: 40),
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      padding: const EdgeInsets.only(left: 12),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          SvgPicture.asset('assets/images/home_bell.svg'),
          if (_unread > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                key: const ValueKey('bell-unread-dot'),
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
            ),
        ],
      ),
      onPressed: _open,
    );
  }
}
