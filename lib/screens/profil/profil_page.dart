import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/models/profile_data.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/edit_profile_sheet.dart';
import 'package:itsbisa/widgets/payout_sheet.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Tab Profil sesuai Figma S01.05 ("Profile / Saved Feedback").
/// Menampilkan data statis saat belum terhubung sesi login/pratinjau,
/// sekaligus siap diintegrasikan melalui callback maupun [CampaignService].
class ProfilPage extends StatefulWidget {
  const ProfilPage({
    super.key,
    this.active = true,
    this.onBack,
    this.initialData,
    this.initialSavedFeedback = false,
    this.onLoadProfile,
    this.onSaveProfile,
    this.onSavePayout,
    this.onSignOut,
  });

  final bool active;
  final VoidCallback? onBack;
  final ProfileViewData? initialData;
  final bool initialSavedFeedback;
  final Future<ProfileViewData> Function()? onLoadProfile;
  final Future<void> Function(String fullName)? onSaveProfile;
  final Future<void> Function(PayoutInfo updated)? onSavePayout;
  final Future<void> Function()? onSignOut;

  @override
  State<ProfilPage> createState() => _ProfilPageState();
}

class _ProfilPageState extends State<ProfilPage>
    with RefreshVisiblePage<ProfilPage> {
  @override
  bool get activeForRefresh => widget.active;

  @override
  List<String> get refreshTables => const ['profiles'];
  @override
  Map<String, String> get refreshRowFilters => {
    'profiles': _safeCurrentUser()?.id ?? '',
  };

  @override
  Future<void> refreshVisibleData() => _loadProfile();

  late ProfileViewData _data = widget.initialData ?? ProfileViewData.sample();
  late bool _showSavedFeedback = widget.initialSavedFeedback;
  bool _loading = false;
  bool _profileLoaded = false;
  int _profileLoadVersion = 0;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void didUpdateWidget(covariant ProfilPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _loadProfile();
    }
  }

  User? _safeCurrentUser() {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      // Aman saat dijalankan di widget test atau mode pratinjau tanpa Supabase.
      return null;
    }
  }

  Future<void> _loadProfile() async {
    final user = _safeCurrentUser();
    if (widget.onLoadProfile == null &&
        (widget.initialData != null || user == null)) {
      return;
    }

    final loadVersion = ++_profileLoadVersion;
    setState(() {
      _loading = !_profileLoaded;
      _loadError = null;
    });

    try {
      final loaded = widget.onLoadProfile != null
          ? await widget.onLoadProfile!()
          : ProfileViewData.fromPayoutInfo(
              await CampaignService.fetchMyProfile(),
              email: user?.email ?? '-',
            );
      if (!mounted || loadVersion != _profileLoadVersion) return;
      setState(() {
        _data = loaded;
        _profileLoaded = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || loadVersion != _profileLoadVersion) return;
      setState(() {
        _loadError = e;
        _loading = false;
      });
    }
  }

  Future<void> _openEditProfile() async {
    final hasSession = _safeCurrentUser() != null;
    final updatedName = await EditProfileSheet.show(
      context,
      initialName: _data.fullName,
      email: _data.email,
      onSave:
          widget.onSaveProfile ??
          (hasSession ? CampaignService.updateProfileName : null),
    );
    if (updatedName == null || !mounted) return;
    setState(() {
      _data = _data.copyWith(fullName: updatedName);
      _showSavedFeedback = true;
    });
    if (hasSession && widget.onLoadProfile == null) await _loadProfile();
  }

  Future<void> _openEditPayout() async {
    final hasSession = _safeCurrentUser() != null;
    final onSave =
        widget.onSavePayout ?? (hasSession ? null : (PayoutInfo _) async {});
    final updated = await PayoutSheet.showWithResult(
      context,
      _data.payout,
      onSave: onSave,
    );
    if (updated == null || !mounted) return;

    final updatedName = (updated.fullName ?? '').trim();
    setState(() {
      _data = _data.copyWith(
        fullName: updatedName.isEmpty ? _data.fullName : updatedName,
        payout: updated,
      );
      _showSavedFeedback = true;
    });
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => const _SignOutConfirmDialog(),
    );
    if (confirmed != true || !mounted) return;

    try {
      if (widget.onSignOut != null) {
        await widget.onSignOut!();
        return;
      }

      if (_safeCurrentUser() == null) {
        showSnack(context, 'Mode pratinjau: keluar akun.');
        return;
      }

      await Supabase.instance.client.auth.signOut();
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.authGate,
          (_) => false,
        );
      }
    } catch (_) {
      if (mounted) showSnack(context, 'Gagal keluar. Coba lagi.');
    }
  }

  void _handleBack() {
    if (widget.onBack != null) {
      widget.onBack!();
    } else {
      Navigator.maybePop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.chevron_left, size: 28),
          onPressed: _handleBack,
        ),
        title: const Text('Profil'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadProfile,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: AppColors.primaryLight,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                    if (_loadError != null) ...[
                      ErrorRetry(error: _loadError!, onRetry: _loadProfile),
                      const SizedBox(height: 14),
                    ],
                    _ProfileHeaderCard(
                      data: _data,
                      showSavedFeedback: _showSavedFeedback,
                      onEditProfile: _openEditProfile,
                    ),
                    const SizedBox(height: 14),
                    _PayoutSummaryCard(
                      data: _data,
                      onEditPayout: _openEditPayout,
                    ),
                    const SizedBox(height: 14),
                    _DonorBadgesCard(badges: _data.badges),
                    const SizedBox(height: 14),
                    _ProfileCard(
                      child: Material(
                        color: AppColors.surface,
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.campaign_outlined,
                            color: AppColors.navy,
                          ),
                          title: const Text('Kampanye Saya'),
                          subtitle: const Text(
                            'Ajukan dan kelola kampanye Anda',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRoutes.myCampaigns,
                          ),
                        ),
                      ),
                    ),
                    if (!_loading && _loadError == null && _data.isAdmin) ...[
                      const SizedBox(height: 14),
                      _ProfileCard(
                        child: Material(
                          color: AppColors.surface,
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.admin_panel_settings_outlined,
                              color: AppColors.navy,
                            ),
                            title: const Text('Panel Admin'),
                            subtitle: const Text(
                              'Verifikasi kampanye dan pencairan dana',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () =>
                                Navigator.pushNamed(context, AppRoutes.admin),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                color: AppColors.surface,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _confirmSignOut,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  child: const Text('Keluar dari akun'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  const _ProfileHeaderCard({
    required this.data,
    required this.showSavedFeedback,
    required this.onEditProfile,
  });

  final ProfileViewData data;
  final bool showSavedFeedback;
  final VoidCallback onEditProfile;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasAvatarUrl = (data.avatarUrl ?? '').trim().isNotEmpty;

    return _ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: AppColors.avatarLight,
            backgroundImage: hasAvatarUrl
                ? NetworkImage(data.avatarUrl!)
                : null,
            child: hasAvatarUrl
                ? null
                : const Icon(
                    Icons.person_outline,
                    size: 30,
                    color: AppColors.textSecondary,
                  ),
          ),
          const SizedBox(height: 16),
          Text(
            data.fullName,
            style: textTheme.headlineSmall?.copyWith(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            data.email,
            style: textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
          if (showSavedFeedback) ...[
            const SizedBox(height: 12),
            Text(
              'Perubahan berhasil disimpan',
              style: textTheme.bodySmall?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.primaryDark,
              ),
            ),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Ubah Profil',
            height: 46,
            onPressed: onEditProfile,
          ),
        ],
      ),
    );
  }
}

class _PayoutSummaryCard extends StatelessWidget {
  const _PayoutSummaryCard({required this.data, required this.onEditPayout});

  final ProfileViewData data;
  final VoidCallback onEditPayout;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final detailStyle = textTheme.bodyMedium?.copyWith(
      fontSize: 14,
      height: 1.45,
      color: AppColors.textSecondary,
    );

    return _ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rekening & e-wallet',
            style: textTheme.titleLarge?.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          if (data.hasPayout) ...[
            Text(data.payoutSummaryLine, style: detailStyle),
            const SizedBox(height: 2),
            Text(data.payoutHolderName, style: detailStyle),
          ] else
            Text('Rekening atau e-wallet belum diisi.', style: detailStyle),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Atur Rekening',
            height: 46,
            onPressed: onEditPayout,
          ),
        ],
      ),
    );
  }
}

class _DonorBadgesCard extends StatelessWidget {
  const _DonorBadgesCard({required this.badges});

  final List<DonorBadge> badges;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return _ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Lencana donatur',
            style: textTheme.titleLarge?.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Koleksi lencana dari partisipasi donasi berhasil Anda.',
            style: textTheme.bodySmall?.copyWith(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          if (badges.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final badge in badges)
                  Chip(
                    avatar: Icon(
                      badge.icon,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    label: Text(badge.title),
                    backgroundColor: AppColors.primaryLight,
                    side: BorderSide.none,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Lihat Lencana',
            height: 46,
            onPressed: () => Navigator.pushNamed(context, AppRoutes.badges),
          ),
        ],
      ),
    );
  }
}

class _SignOutConfirmDialog extends StatelessWidget {
  const _SignOutConfirmDialog();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Dialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Keluar dari akun?',
              style: textTheme.titleLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Anda perlu masuk kembali untuk berdonasi atau mengelola kampanye.',
              style: textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            PrimaryButton(
              label: 'Tetap Masuk',
              height: 48,
              onPressed: () => Navigator.pop(context, false),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Ya, Keluar',
              height: 48,
              color: AppColors.danger,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
  }
}
