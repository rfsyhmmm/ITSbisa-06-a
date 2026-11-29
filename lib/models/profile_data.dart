import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign_extras.dart';

/// Item lencana donatur (disiapkan untuk integrasi fitur lencana S10).
class DonorBadge {
  const DonorBadge({
    required this.id,
    required this.title,
    this.description,
    this.icon = Icons.workspace_premium_outlined,
  });

  final String id;
  final String title;
  final String? description;
  final IconData icon;
}

/// Model tampilan halaman Profil (S01.05).
/// Mendukung data statis pratinjau sekaligus siap dihubungkan ke Supabase.
class ProfileViewData {
  const ProfileViewData({
    required this.fullName,
    required this.email,
    required this.payout,
    this.avatarUrl,
    this.badges = const [],
    this.role = 'user',
  });

  final String fullName;
  final String email;
  final String? avatarUrl;
  final PayoutInfo payout;
  final List<DonorBadge> badges;
  final String role;
  bool get isAdmin => role == 'admin';

  bool get hasPayout => payout.isComplete;

  /// Format ringkas sesuai Figma: "Bank Contoh · • • • • 0000".
  String get payoutSummaryLine {
    final bank = (payout.bankName ?? '').trim();
    final digits = (payout.accountNumber ?? '').trim();
    final suffix = digits.length >= 4
        ? digits.substring(digits.length - 4)
        : digits;
    final masked = suffix.isEmpty ? '' : '• • • • $suffix';
    if (bank.isEmpty) return masked;
    if (masked.isEmpty) return bank;
    return '$bank · $masked';
  }

  String get payoutHolderName {
    final holder = (payout.accountHolder ?? '').trim();
    return holder.isEmpty ? fullName : holder;
  }

  ProfileViewData copyWith({
    String? fullName,
    String? email,
    String? avatarUrl,
    PayoutInfo? payout,
    List<DonorBadge>? badges,
    String? role,
  }) => ProfileViewData(
    fullName: fullName ?? this.fullName,
    email: email ?? this.email,
    avatarUrl: avatarUrl ?? this.avatarUrl,
    payout: payout ?? this.payout,
    badges: badges ?? this.badges,
    role: role ?? this.role,
  );

  /// Membuat data tampilan dari respons backend `CampaignService.fetchMyProfile`.
  factory ProfileViewData.fromPayoutInfo(
    PayoutInfo info, {
    required String email,
    String fallbackName = 'Sahabat ITS',
  }) {
    final name = (info.fullName ?? '').trim();
    return ProfileViewData(
      fullName: name.isEmpty ? fallbackName : name,
      email: email.trim().isEmpty ? '-' : email.trim(),
      payout: info,
      role: info.role,
    );
  }

  /// Data statis bawaan sesuai frame Figma S01.05 untuk pratinjau atau fallback.
  factory ProfileViewData.sample() => const ProfileViewData(
    fullName: 'Sahabat ITS',
    email: 'sahabat@student.its.ac.id',
    payout: PayoutInfo(
      fullName: 'Sahabat ITS',
      payoutMethod: 'bank',
      bankName: 'Bank Contoh',
      accountNumber: '0000',
      accountHolder: 'Sahabat ITS',
    ),
  );
}
