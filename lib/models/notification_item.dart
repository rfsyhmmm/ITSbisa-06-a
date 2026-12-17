import 'package:itsbisa/utils/parse.dart';

/// Satu baris dari tabel `public.notifications` (F18).
class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    this.referenceId,
    this.isRead = false,
    this.createdAt,
  });

  final String id;
  final String type;
  final String title;
  final String message;
  final String? referenceId;
  final bool isRead;
  final DateTime? createdAt;

  factory NotificationItem.fromMap(Map<String, dynamic> map) {
    return NotificationItem(
      id: map['id']?.toString() ?? '',
      type: map['type']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      message: map['message']?.toString() ?? '',
      referenceId: map['reference_id']?.toString(),
      isRead: map['is_read'] == true,
      createdAt: asDate(map['created_at'])?.toLocal(),
    );
  }

  NotificationItem copyWith({bool? isRead}) => NotificationItem(
        id: id,
        type: type,
        title: title,
        message: message,
        referenceId: referenceId,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );

  /// Kelompok notifikasi untuk menentukan ikon dan warna.
  NotificationCategory get category {
    switch (type) {
      case 'donation_received':
      case 'payment_success':
        return NotificationCategory.money;
      case 'goods_offer':
      case 'goods_review':
      case 'goods_handover':
      case 'goods_received':
        return NotificationCategory.goods;
      case 'badge_awarded':
        return NotificationCategory.badge;
      case 'payment_failed':
      case 'disbursement_revision':
        return NotificationCategory.warning;
      default:
        return NotificationCategory.info;
    }
  }
}

enum NotificationCategory { money, goods, badge, warning, info }
