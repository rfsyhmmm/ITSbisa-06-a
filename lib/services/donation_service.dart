import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:itsbisa/models/donation.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/utils/parse.dart';

/// Hasil pembatalan pembayaran tertunda dari Edge Function `cancel-donation`.
class CancelDonationResult {
  const CancelDonationResult({
    required this.result,
    this.processed = 0,
    this.cancelled = 0,
    this.settled = 0,
    this.manualReview = 0,
  });

  final String result;
  final int processed;
  final int cancelled;
  final int settled;
  final int manualReview;
}

/// Donasi dan pembayaran Midtrans (F07, F08).
class DonationService {
  DonationService._();

  static const minAmount = 5000;
  static const maxAmount = 100000000;
  static const defaultMobileFinishUrl = 'itsbisa://payment-finish';

  static SupabaseClient get _db => Supabase.instance.client;

  /// Menentukan URL kembali dari Midtrans Snap setelah pembayaran selesai.
  static String resolveFinishUrl({bool? isWeb, Uri? baseUri}) {
    final web = isWeb ?? kIsWeb;
    if (!web) return defaultMobileFinishUrl;
    final uri = baseUri ?? Uri.base;
    if ((uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      return '${uri.origin}/';
    }
    return defaultMobileFinishUrl;
  }

  /// Membaca `order_id` dari URL redirect Midtrans (`/?order_id=...` atau `#/?order_id=...`).
  static String? extractPaymentReturnOrderId(Uri uri) {
    final direct = uri.queryParameters['order_id']?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final fragment = uri.fragment.trim();
    if (fragment.contains('order_id=')) {
      final normalized = fragment.startsWith('/') ? fragment : '/$fragment';
      final parsed = Uri.tryParse(normalized);
      final fromFragment = parsed?.queryParameters['order_id']?.trim();
      if (fromFragment != null && fromFragment.isNotEmpty) return fromFragment;
    }
    return null;
  }

  /// Menentukan nama tampilan donatur dari profil, metadata akun, atau prefix email.
  static String resolveDonorDisplayName({
    String? profileFullName,
    String? metadataFullName,
    String? email,
    String fallback = 'Pengguna ITS',
  }) {
    final profile = (profileFullName ?? '').trim();
    if (profile.isNotEmpty) return profile;
    final meta = (metadataFullName ?? '').trim();
    if (meta.isNotEmpty) return meta;
    final trimmedEmail = (email ?? '').trim();
    final atIndex = trimmedEmail.indexOf('@');
    if (atIndex > 0) {
      final prefix = trimmedEmail.substring(0, atIndex).trim();
      if (prefix.isNotEmpty) return prefix;
    }
    return fallback;
  }

  /// Fallback sinkron nama tampilan dari sesi aktif (aman dipanggil sebelum Supabase diinisialisasi).
  static String currentUserDisplayNameSync({
    String fallback = 'Pengguna ITS',
  }) {
    try {
      final user = _db.auth.currentUser;
      if (user == null) return fallback;
      final rawMeta = user.userMetadata?['full_name'];
      return resolveDonorDisplayName(
        metadataFullName: rawMeta is String ? rawMeta : null,
        email: user.email,
        fallback: fallback,
      );
    } catch (_) {
      return fallback;
    }
  }

  /// Membaca nama tampilan pengguna saat ini dari `profiles.full_name` dengan fallback metadata/email.
  static Future<String> fetchMyDisplayName({
    String fallback = 'Pengguna ITS',
  }) async {
    User? user;
    try {
      user = _db.auth.currentUser;
    } catch (_) {
      return fallback;
    }
    if (user == null) return fallback;
    String? profileFullName;
    try {
      final row = await _db
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();
      final raw = row?['full_name'];
      if (raw is String) profileFullName = raw;
    } catch (_) {
      // Abaikan kegagalan baca profil; gunakan metadata atau prefix email.
    }
    final rawMeta = user.userMetadata?['full_name'];
    return resolveDonorDisplayName(
      profileFullName: profileFullName,
      metadataFullName: rawMeta is String ? rawMeta : null,
      email: user.email,
      fallback: fallback,
    );
  }

  /// Membuat donasi lewat Edge Function create-donation.
  /// Edge Function memanggil RPC create_donation lalu Midtrans Snap.
  static Future<DonationCheckout> createDonation({
    required String campaignId,
    required String requestId,
    required int amount,
    required bool isAnonymous,
    String? message,
    String? finishUrl,
  }) async {
    if (amount < minAmount || amount > maxAmount) {
      throw const ItsbisaException('Nominal donasi Rp5.000–Rp100.000.000');
    }
    final resolvedFinishUrl = (finishUrl ?? resolveFinishUrl()).trim();
    final res = await _db.functions.invoke(
      'create-donation',
      body: {
        'campaign_id': campaignId,
        'request_id': requestId,
        'amount': amount,
        'is_anonymous': isAnonymous,
        'message': (message ?? '').trim().isEmpty ? null : message!.trim(),
        'finish_url': resolvedFinishUrl.isEmpty
            ? resolveFinishUrl()
            : resolvedFinishUrl,
      },
    );
    final data = res.data;
    if (data is! Map || data['redirect_url'] == null) {
      throw ItsbisaException(
        data is Map && data['error'] is String
            ? data['error'] as String
            : 'Gagal membuat transaksi',
      );
    }
    return DonationCheckout(
      donationId: data['donation_id'] as String,
      orderId: data['order_id'] as String,
      redirectUrl: data['redirect_url'] as String,
    );
  }

  /// Membuka halaman pembayaran Midtrans Snap (Custom Tab di mobile, tab yang sama di web).
  static Future<void> openPayment(String redirectUrl) async {
    final ok = await launchUrl(
      Uri.parse(redirectUrl),
      mode: LaunchMode.inAppBrowserView,
      webOnlyWindowName: kIsWeb ? '_self' : null,
    );
    if (!ok) {
      throw const ItsbisaException('Halaman pembayaran tidak dapat dibuka');
    }
  }

  static Future<void> syncStatus({
    String? donationId,
    String? campaignId,
  }) async {
    await _db.functions.invoke(
      'sync-donation-status',
      body: {'donation_id': ?donationId, 'campaign_id': ?campaignId},
    );
  }

  static final Set<String> _autoCancelled = {};

  /// Membatalkan otomatis semua pembayaran tertunda pada kampanye yang sudah
  /// selesai (target tercapai atau tenggat habis), agar donatur tidak bisa
  /// lagi menyelesaikan pembayaran lama dan pencairan tidak terhalang.
  /// Dijalankan sekali per kampanye per sesi; kegagalan diabaikan karena
  /// transaksi tetap kedaluwarsa sendiri setelah 24 jam.
  static Future<CancelDonationResult?> autoCancelPendingForClosedCampaign(
    String campaignId,
  ) async {
    if (!_autoCancelled.add(campaignId)) return null;
    try {
      return await cancelDonation(
        campaignId: campaignId,
        reason: 'campaign_closed',
      );
    } catch (_) {
      _autoCancelled.remove(campaignId);
      return null;
    }
  }

  /// Membatalkan pembayaran tertunda (satuan oleh donatur/admin atau massal oleh penggalang).
  static Future<CancelDonationResult> cancelDonation({
    String? donationId,
    String? campaignId,
    String? reason,
  }) async {
    final normalizedReason = (reason ?? '').trim();
    final res = await _db.functions.invoke(
      'cancel-donation',
      body: {
        'donation_id': ?donationId,
        'campaign_id': ?campaignId,
        if (normalizedReason.isNotEmpty) 'reason': normalizedReason,
      },
    );
    final data = res.data;
    if (data is! Map) {
      throw const ItsbisaException('Pembayaran belum dapat dibatalkan.');
    }
    if (data['error'] is String && (data['error'] as String).isNotEmpty) {
      throw ItsbisaException(data['error'] as String);
    }
    final result = data['result'];
    if (result is! String || result.isEmpty) {
      throw const ItsbisaException('Pembayaran belum dapat dibatalkan.');
    }
    return CancelDonationResult(
      result: result,
      processed: asInt(data['processed']),
      cancelled: asInt(data['cancelled']),
      settled: asInt(data['settled']),
      manualReview: asInt(data['manual_review']),
    );
  }

  /// Status donasi terbaru (pending, paid, failed, expired, refunded).
  static Future<String> fetchStatus(String donationId) async {
    final row = await _db
        .from('donations')
        .select('status')
        .eq('id', donationId)
        .single();
    return row['status'] as String;
  }

  static Future<Donation> fetchDonation(String donationId) async {
    final row = await _db
        .from('donations')
        .select(_select)
        .eq('id', donationId)
        .single();
    return Donation.fromMap(row);
  }

  /// Riwayat donasi milik pengguna (F08).
  static Future<List<Donation>> fetchMyDonations() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return [];
    final rows = await _db
        .from('donations')
        .select(_select)
        .eq('donor_id', uid)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map(Donation.fromMap).toList();
  }

  /// Mencari donasi milik pengguna berdasarkan `order_id` redirect Midtrans dan menyinkronkan statusnya.
  static Future<Donation?> fetchDonationByOrderId(String orderId) async {
    final target = orderId.trim();
    if (target.isEmpty) return null;
    final list = await fetchMyDonations();
    Donation? match;
    for (final item in list) {
      if (item.orderId == target) {
        match = item;
        break;
      }
    }
    if (match == null) return null;
    if (match.isPending) {
      try {
        await syncStatus(donationId: match.id);
      } catch (_) {
        // Tetap baca data donasi terbaru walau sinkronisasi jaringan sempat gagal.
      }
      try {
        match = await fetchDonation(match.id);
      } catch (_) {
        // Kembalikan data terakhir yang berhasil terbaca.
      }
    }
    return match;
  }

  // Kolom payment_transactions dibatasi grant: jangan pakai `*` untuk tabel itu.
  static const _select =
      'id, request_id, campaign_id, amount, status, is_anonymous, message, paid_at, created_at, '
      'campaigns(title, cover_image_url, status, deadline), '
      'payment_transactions(order_id, payment_type, status, redirect_url, expiry_time)';
}
