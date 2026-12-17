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

  static const _moneyTypes = {
    'donation_received',
    'payment_success',
    'payment_failed',
    'disbursement_paid',
    'disbursement_revision',
    'report_published',
  };

  static const _goodsTypes = {
    'goods_offer',
    'goods_review',
    'goods_handover',
    'goods_received',
  };

  bool get isMoneyRelated => _moneyTypes.contains(type);
  bool get isGoodsRelated => _goodsTypes.contains(type);

  /// Halaman yang dibuka saat notifikasi diklik, atau null jika tidak ada.
  ///
  /// Arti `reference_id` mengikuti fungsi SQL yang membuat notifikasi:
  /// notifikasi barang memakai id tawaran (goods_donations), lencana memakai
  /// id lencana, dan sisanya memakai id kampanye.
  NotificationTarget? get target {
    if (type == 'badge_awarded') {
      return const NotificationTarget(NotificationTargetKind.badges);
    }
    final ref = referenceId;
    if (ref == null || ref.isEmpty) return null;
    final kind = switch (type) {
      'goods_offer' => NotificationTargetKind.goodsOfferOwner,
      'goods_review' ||
      'goods_handover' ||
      'goods_received' =>
        NotificationTargetKind.goodsOfferDetail,
      'donation_received' ||
      'campaign_completed' ||
      'disbursement_paid' ||
      'disbursement_revision' =>
        NotificationTargetKind.ownerCampaign,
      'payment_success' ||
      'payment_failed' ||
      'report_published' ||
      'campaign_update' =>
        NotificationTargetKind.campaignDetail,
      _ => null,
    };
    return kind == null ? null : NotificationTarget(kind, ref);
  }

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

/// Pilihan filter di halaman notifikasi.
enum NotificationFilter {
  all('Semua'),
  unread('Belum dibaca'),
  money('Dana'),
  goods('Barang');

  const NotificationFilter(this.label);
  final String label;

  bool matches(NotificationItem item) => switch (this) {
        NotificationFilter.all => true,
        NotificationFilter.unread => !item.isRead,
        NotificationFilter.money => item.isMoneyRelated,
        NotificationFilter.goods => item.isGoodsRelated,
      };
}

/// Halaman tujuan saat notifikasi diklik.
enum NotificationTargetKind {
  /// Detail kampanye (sisi donatur). `reference_id` = id kampanye.
  campaignDetail,

  /// Kelola kampanye (sisi pemilik): kampanye dana ke Kelola Kampanye,
  /// kampanye barang ke Kelola Tawaran. `reference_id` = id kampanye.
  ownerCampaign,

  /// Detail tawaran barang (sisi donatur). `reference_id` = id tawaran.
  goodsOfferDetail,

  /// Kelola tawaran barang (sisi pemilik). `reference_id` = id tawaran,
  /// id kampanyenya dicari dulu dari tabel goods_donations.
  goodsOfferOwner,

  /// Halaman lencana di Profil.
  badges,
}

class NotificationTarget {
  const NotificationTarget(this.kind, [this.referenceId]);
  final NotificationTargetKind kind;
  final String? referenceId;
}
