import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/routes/main_tab_navigation.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/campaign_cover.dart';
import 'package:itsbisa/widgets/image_preview_dialog.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/primary_button.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:itsbisa/widgets/share_campaign_sheet.dart';
import 'package:itsbisa/widgets/status_chip.dart';

const _detailHeading = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
const _detailMuted = Color(0xFF4D4D4D);
const _detailWidth = 560.0;

class CampaignDetailPage extends StatefulWidget {
  const CampaignDetailPage({super.key, required this.campaign});

  /// Data awal dari daftar. Data terbaru dimuat ulang dari Supabase.
  final Campaign campaign;

  @override
  State<CampaignDetailPage> createState() => _CampaignDetailPageState();
}

typedef _DetailRequests = ({
  Future<Campaign?> campaign,
  Future<List<DonorEntry>> donors,
  Future<List<CampaignUpdate>> updates,
  Future<_CampaignFunding> funding,
});

typedef _CampaignFunding = ({
  List<FundReport> reports,
  CampaignFundSummary? summary,
});

class _CampaignDetailPageState extends State<CampaignDetailPage>
    with RefreshVisiblePage<CampaignDetailPage> {
  @override
  List<String> get refreshTables => const [
    'campaigns',
    'campaign_updates',
    'disbursements',
    'fund_usage_reports',
  ];

  @override
  Future<void> refreshVisibleData() => _refresh();

  late _DetailRequests _requests = _load();

  _DetailRequests _load() {
    final id = widget.campaign.id;
    final campaign = CampaignService.fetchCampaign(id);
    return (
      campaign: campaign,
      donors: CampaignService.fetchDonors(id),
      updates: CampaignService.fetchUpdates(id),
      funding: _loadFunding(id, campaign),
    );
  }

  Future<_CampaignFunding> _loadFunding(
    String id,
    Future<Campaign?> campaignRequest,
  ) async {
    final (campaign, reports) = await (
      campaignRequest,
      CampaignService.fetchReports(id),
    ).wait;
    final summary = await CampaignService.fetchFundSummary(
      id,
      fallbackCampaign: campaign ?? widget.campaign,
      fallbackReports: reports,
    );
    return (reports: reports, summary: summary);
  }

  Future<void> _refresh() async {
    final requests = _load();
    setState(() => _requests = requests);
    try {
      await (
        requests.campaign,
        requests.donors,
        requests.updates,
        requests.funding,
      ).wait;
    } catch (_) {
      // FutureBuilder menampilkan gagal muat dan tombol coba lagi.
    }
  }

  void _openTab(int index) {
    final request = MainTabNavigation.of(context);
    if (request == null) return;
    request.value = index;
    request.value = null;
    Navigator.of(context).popUntil(
      (route) => route.settings.name == AppRoutes.authGate || route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final bodyStyle = textTheme.titleLarge!;
    return FutureBuilder<Campaign?>(
      future: _requests.campaign,
      builder: (context, snap) {
        final c = snap.data ?? widget.campaign;
        final canDonate = snap.hasData && !snap.hasError && c.acceptsDonation;
        final uid = Supabase.instance.client.auth.currentUser?.id;
        return Scaffold(
          backgroundColor: AppColors.primaryLight,
          appBar: AppBar(
            backgroundColor: AppColors.surface,
            foregroundColor: const Color(0xFF232933),
            systemOverlayStyle: SystemUiOverlayStyle.dark,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
            ),
            centerTitle: true,
            leading: IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => Navigator.maybePop(context),
              icon: const _DetailIcon('back', size: 24),
            ),
            title: Text(
              c.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyLarge?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF232933),
              ),
            ),
            actions: [
              SizedBox(
                width: 56,
                child: IconButton(
                  tooltip: 'Bagikan kampanye',
                  onPressed: () => ShareCampaignSheet.show(context, c),
                  icon: const _DetailIcon('share', size: 20),
                ),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: _detailWidth),
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: DefaultTextStyle(
                      style: bodyStyle.copyWith(
                        color: const Color(0xFF333333),
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0,
                        height: 1.4,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 24,
                        children: [
                          FutureBuilder<List<CampaignUpdate>>(
                            future: _requests.updates,
                            builder: (context, updates) => _CampaignGallery(
                              title: c.title,
                              coverUrl: c.coverImageUrl,
                              updates: updates.data ?? const [],
                            ),
                          ),
                          _CampaignSummary(campaign: c),
                          _Campaigner(campaign: c),
                          _CampaignNews(story: c.story),
                          FutureBuilder<List<DonorEntry>>(
                            future: _requests.donors,
                            builder: (context, donors) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 24,
                              children: [
                                _DonorsSection(
                                  snapshot: donors,
                                  total: c.donorCount,
                                  onRetry: _refresh,
                                ),
                                if (donors.data case final entries?
                                    when entries.any(
                                      (d) =>
                                          d.message?.trim().isNotEmpty ?? false,
                                    ))
                                  _WishesSection(donors: entries),
                              ],
                            ),
                          ),
                          FutureBuilder<List<CampaignUpdate>>(
                            future: _requests.updates,
                            builder: (context, updates) {
                              if (updates.data case final entries?
                                  when entries.isNotEmpty) {
                                return _UpdatesSection(updates: entries);
                              }
                              return const SizedBox.shrink();
                            },
                          ),
                          FutureBuilder<_CampaignFunding>(
                            future: _requests.funding,
                            builder: (context, funding) {
                              if (snap.hasError) return const SizedBox.shrink();
                              if (funding.hasError) {
                                return ErrorRetry(
                                  error: funding.error!,
                                  onRetry: _refresh,
                                );
                              }
                              final data = funding.data;
                              if (data == null ||
                                  (data.reports.isEmpty &&
                                      !const [
                                        CampaignStatus.completed,
                                        CampaignStatus.disbursed,
                                        CampaignStatus.reported,
                                      ].contains(c.status))) {
                                return const SizedBox.shrink();
                              }
                              return _FundAllocationSection(
                                campaign: c,
                                summary: data.summary,
                                reports: data.reports,
                              );
                            },
                          ),
                          if (c.ownerId == uid)
                            InfoCard(
                              overline: joinLabel([
                                'Kampanye Anda',
                                c.statusLabel,
                              ]),
                              title: 'Kelola kampanye',
                              titleSize: 16,
                              children: [
                                const CardText(
                                  'Pantau status, ajukan pencairan, dan unggah laporan.',
                                ),
                                CardButton(
                                  label: 'Kelola Kampanye',
                                  onPressed: () => Navigator.pushNamed(
                                    context,
                                    c.isMoney
                                        ? AppRoutes.manageCampaign
                                        : AppRoutes.goodsManage,
                                    arguments: c,
                                  ),
                                ),
                              ],
                            ),
                          if (snap.hasError)
                            ErrorRetry(error: snap.error!, onRetry: _refresh),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: _DetailBottomBar(
            onTabSelected: _openTab,
            onDonate: canDonate
                ? () => Navigator.pushNamed(
                    context,
                    AppRoutes.donationForm,
                    arguments: c,
                  )
                : null,
          ),
        );
      },
    );
  }
}

class _DetailIcon extends StatelessWidget {
  const _DetailIcon(this.name, {required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: SvgPicture.asset('assets/images/donation_detail_$name.svg'),
  );
}

class _DetailBottomBar extends StatelessWidget {
  const _DetailBottomBar({required this.onTabSelected, required this.onDonate});

  final ValueChanged<int> onTabSelected;
  final VoidCallback? onDonate;

  @override
  Widget build(BuildContext context) {
    const labels = ['Home', 'Donasi', 'Riwayat', 'Profil'];
    const icons = ['home', 'donations', 'history', 'profile'];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onDonate != null)
          Container(
            constraints: const BoxConstraints(maxWidth: _detailWidth),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: FilledButtonTheme(
              data: FilledButtonThemeData(
                style: FilledButtonTheme.of(context).style?.copyWith(
                  textStyle: WidgetStatePropertyAll(
                    Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontSize: 16),
                  ),
                ),
              ),
              child: PrimaryButton(
                label: 'Donasi',
                height: 52,
                onPressed: onDonate,
              ),
            ),
          ),
        DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            boxShadow: [
              BoxShadow(
                color: Color(0x40000000),
                offset: Offset(0, -2),
                blurRadius: 2,
              ),
            ],
          ),
          child: Material(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == 1,
                        child: InkWell(
                          onTap: () => onTabSelected(i),
                          child: Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 4,
                              children: [
                                _DetailIcon(icons[i], size: 24),
                                Text(
                                  labels[i],
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        fontSize: 12,
                                        color: i == 1
                                            ? AppColors.primary
                                            : const Color(0xFF98A6BD),
                                        fontWeight: i == 1
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CampaignGallery extends StatefulWidget {
  const _CampaignGallery({
    required this.title,
    required this.coverUrl,
    required this.updates,
  });

  final String title;
  final String? coverUrl;
  final List<CampaignUpdate> updates;

  @override
  State<_CampaignGallery> createState() => _CampaignGalleryState();
}

class _CampaignGalleryState extends State<_CampaignGallery> {
  String? _selectedUrl;

  @override
  Widget build(BuildContext context) {
    final photos = {
      if (widget.coverUrl case final String url) url.trim(),
      for (final update in widget.updates)
        if (update.imageUrl case final String url) url.trim(),
    }.where((url) => url.isNotEmpty).take(4).toList();
    final mainUrl = photos.contains(_selectedUrl)
        ? _selectedUrl
        : photos.firstOrNull;

    // Kampanye tanpa foto: satu placeholder bergambar ikon, tanpa deretan
    // kotak thumbnail kosong.
    if (photos.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxWidth * 189 / 328;
          return ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: height,
              width: double.infinity,
              color: AppColors.primaryLight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 8,
                children: [
                  Icon(
                    Icons.volunteer_activism,
                    size: height * 0.3,
                    color: AppColors.primary,
                  ),
                  const Text(
                    'Belum ada foto kampanye',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return Column(
      spacing: 16,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final cover = CampaignCover(
              url: mainUrl,
              height: constraints.maxWidth * 189 / 328,
              radius: 16,
              showPlaceholderIcon: false,
            );
            if (mainUrl == null) return cover;
            return TappableImagePreview(
              borderRadius: BorderRadius.circular(16),
              onTap: () => ImagePreviewDialog.showNetwork(
                context,
                mainUrl,
                title: widget.title,
              ),
              child: cover,
            );
          },
        ),
        Row(
          spacing: 8,
          children: [
            for (var index = 0; index < 4; index++)
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final url = index < photos.length ? photos[index] : null;
                    final cover = CampaignCover(
                      url: url,
                      height: constraints.maxWidth * 59 / 76,
                      radius: 8,
                      showPlaceholderIcon: false,
                    );
                    if (url == null) return cover;
                    return Semantics(
                      button: true,
                      selected: url == mainUrl,
                      label: 'Foto kampanye ${index + 1}',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _selectedUrl = url),
                        child: cover,
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _CampaignSummary extends StatelessWidget {
  const _CampaignSummary({required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final deadline = c.deadline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Text(
                    c.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _detailHeading,
                  ),
                  if (c.createdAt case final date?)
                    Text(
                      DateFormat.yMMMMd('en_US').format(date.toLocal()),
                      style: const TextStyle(color: _detailMuted),
                    ),
                ],
              ),
            ),
            const _DetailBadge(
              label: 'Donation',
              color: AppColors.avatarLight,
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              fontSize: 11,
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: formatRupiah(c.collectedAmount),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: ' dari ${formatRupiah(c.targetAmount)}'),
                ],
              ),
            ),
            LinearProgressIndicator(
              value: c.progress,
              minHeight: 4,
              borderRadius: BorderRadius.circular(4),
              backgroundColor: const Color(0xFFCCCCCC),
              color: AppColors.primary,
            ),
          ],
        ),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${c.donorCount}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const TextSpan(text: ' Donatur'),
                  ],
                ),
                style: const TextStyle(fontSize: 11),
              ),
            ),
            if (deadline != null || c.isTargetReached)
              Expanded(
                child: Text(
                  c.isTargetReached
                      ? 'Target tercapai'
                      : c.acceptsDonation
                      ? 'Sisa ${c.daysLeft} hari'
                      : 'Berakhir ${formatDate(deadline)}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 11),
                ),
              ),
          ],
        ),
        if (!c.isActive)
          Align(
            alignment: Alignment.centerLeft,
            child: StatusChip(
              label: c.statusLabel,
              tone: campaignTone(c.status),
            ),
          ),
      ],
    );
  }
}

class _DetailBadge extends StatelessWidget {
  const _DetailBadge({
    required this.label,
    this.color = AppColors.primaryLight,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    this.fontSize = 13,
  });

  final String label;
  final Color color;
  final EdgeInsets padding;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: AppColors.navy,
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _Campaigner extends StatelessWidget {
  const _Campaigner({required this.campaign});

  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        const Text(
          'Campaigner',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            spacing: 8,
            children: [
              _NameAvatar(name: c.organizer, radius: 26),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        Flexible(
                          child: Text(c.organizer, style: _detailHeading),
                        ),
                        if (c.isVerified)
                          const _DetailIcon('verified', size: 16),
                      ],
                    ),
                    if (c.isVerified)
                      const Text(
                        'Verified Account',
                        style: TextStyle(color: _detailMuted),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NameAvatar extends StatelessWidget {
  const _NameAvatar({
    required this.name,
    required this.radius,
    this.color = AppColors.avatarLight,
  });

  final String name;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    final first = words.firstOrNull;
    final initials = first == null
        ? '?'
        : RegExp(r'^[A-Z]{2,3}$').hasMatch(first)
        ? first
        : words
              .take(2)
              .map((word) => word.characters.first.toUpperCase())
              .join();
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: color,
        child: Text(
          initials,
          style: TextStyle(
            fontSize: radius * .7,
            color: AppColors.navy,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _CampaignNews extends StatefulWidget {
  const _CampaignNews({required this.story});

  final String story;

  @override
  State<_CampaignNews> createState() => _CampaignNewsState();
}

class _CampaignNewsState extends State<_CampaignNews> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    const previewLines = 7;
    final story = widget.story.trim();
    final style = DefaultTextStyle.of(context).style
        .copyWith(color: _detailMuted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        const Text('Berita', style: _detailHeading),
        if (story.isEmpty)
          const Text('Belum ada berita.', style: TextStyle(color: _detailMuted))
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final painter = TextPainter(
                text: TextSpan(text: story, style: style),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: previewLines,
              )..layout(maxWidth: constraints.maxWidth);
              final hasMore = painter.didExceedMaxLines;
              painter.dispose();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    story,
                    maxLines: _expanded ? null : previewLines,
                    overflow: _expanded ? null : TextOverflow.ellipsis,
                    style: style,
                  ),
                  if (hasMore)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: const Color(0xFF116B97),
                      ),
                      onPressed: () => setState(() => _expanded = !_expanded),
                      child: Text(_expanded ? 'Read less' : 'Read more'),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _DetailListHeading extends StatelessWidget {
  const _DetailListHeading(this.title, {this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      if (count case final total?) _DetailBadge(label: '$total'),
      const Spacer(),
      const _DetailIcon('chevron_right', size: 20),
    ],
  );
}

class _DonorsSection extends StatelessWidget {
  const _DonorsSection({
    required this.snapshot,
    required this.total,
    required this.onRetry,
  });

  final AsyncSnapshot<List<DonorEntry>> snapshot;
  final int total;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final donors = snapshot.data ?? const <DonorEntry>[];
    const colors = [
      Color(0xFFFAD2BC),
      AppColors.avatarLight,
      Color(0xFFF6BAC6),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        _DetailListHeading('Donatur', count: total),
        if (snapshot.hasError)
          ErrorRetry(error: snapshot.error!, onRetry: onRetry)
        else if (!snapshot.hasData)
          const Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else if (donors.isEmpty)
          Text(
            total == 0
                ? 'Belum ada donasi berhasil.'
                : 'Belum ada donatur yang bisa ditampilkan.',
            style: const TextStyle(color: _detailMuted),
          ),
        for (final (index, donor) in donors.indexed)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              spacing: 12,
              children: [
                _NameAvatar(
                  name: donor.name,
                  radius: 21,
                  color: colors[index % colors.length],
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        donor.name,
                        style: _detailHeading.copyWith(
                          color: const Color(0xFF36394A),
                        ),
                      ),
                      Text(
                        'Donasi ${formatRupiah(donor.amount)}',
                        style: const TextStyle(color: _detailMuted),
                      ),
                    ],
                  ),
                ),
                if (donor.paidAt case final date?)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 85),
                    child: Text(
                      timeAgo(date),
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF666D80),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _WishesSection extends StatelessWidget {
  const _WishesSection({required this.donors});

  final List<DonorEntry> donors;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      const _DetailListHeading('Ucapan'),
      for (final donor in donors)
        if (donor.message?.trim() case final String message
            when message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    _NameAvatar(name: donor.name, radius: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(donor.name, style: _detailHeading),
                          if (donor.paidAt case final date?)
                            Text(
                              timeAgo(date),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF666D80),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                Text(message),
              ],
            ),
          ),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Text(title, style: _detailHeading),
      child,
    ],
  );
}

class _FundAllocationSection extends StatelessWidget {
  const _FundAllocationSection({
    required this.campaign,
    required this.summary,
    required this.reports,
  });

  final Campaign campaign;
  final CampaignFundSummary? summary;
  final List<FundReport> reports;

  @override
  Widget build(BuildContext context) {
    final collectedAmount =
        summary?.collectedAmount ?? campaign.collectedAmount;
    final isDisbursed =
        summary?.isDisbursed ??
        (campaign.status == CampaignStatus.disbursed ||
            campaign.status == CampaignStatus.reported ||
            reports.isNotEmpty);
    final disbursedAmount =
        summary?.disbursedAmount ?? (isDisbursed ? collectedAmount : 0);
    final disbursedAt = summary?.disbursedAt;
    final totalReported =
        summary?.totalReported ??
        reports.fold<int>(0, (sum, r) => sum + r.totalUsed);
    final remainingUnreported =
        summary?.remainingUnreported ??
        calculateRemainingReportable(
          disbursedAmount: disbursedAmount,
          reports: reports,
        );

    final (statusText, statusTone) = reports.isNotEmpty
        ? (
            remainingUnreported <= 0 && isDisbursed
                ? 'Laporan dipublikasikan · Seluruh dana dilaporkan'
                : 'Laporan dipublikasikan (${reports.length} laporan)',
            StatusTone.success,
          )
        : isDisbursed
        ? (
            disbursedAt != null
                ? 'Dana telah dicairkan pada ${formatDate(disbursedAt)}'
                : 'Dana telah dicairkan',
            StatusTone.info,
          )
        : ('Menunggu pencairan dana', StatusTone.warning);

    return _Section(
      title: 'Alokasi & Penggunaan Dana',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusChip(label: statusText, tone: statusTone),
                if (reports.isNotEmpty &&
                    isDisbursed &&
                    disbursedAt != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Dana dicairkan pada ${formatDate(disbursedAt)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _SummaryRow(
                  label: 'Dana terkumpul',
                  value: formatRupiah(collectedAmount),
                ),
                if (isDisbursed)
                  _SummaryRow(
                    label: 'Dana dicairkan',
                    value: formatRupiah(disbursedAmount),
                  ),
                _SummaryRow(
                  label: 'Total dana dilaporkan',
                  value: formatRupiah(totalReported),
                ),
                _SummaryRow(
                  label: 'Sisa dana belum dilaporkan',
                  value: formatRupiah(remainingUnreported),
                  valueColor: remainingUnreported > 0
                      ? AppColors.warning
                      : (reports.isNotEmpty
                            ? AppColors.success
                            : AppColors.textSecondary),
                  bold: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (reports.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.background,
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                isDisbursed
                    ? 'Dana telah dicairkan ke penggalang. Laporan penggunaan dana beserta bukti sedang disiapkan oleh penggalang.'
                    : 'Dana belum dicairkan ke penggalang. Ringkasan dan laporan penggunaan dana akan diperbarui setelah pencairan dan publikasi laporan.',
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            for (final report in reports)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          formatDate(report.createdAt),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          formatRupiah(report.totalUsed),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.navy,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      report.description,
                      style: const TextStyle(height: 1.5),
                    ),
                    if (report.evidenceUrls.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 90,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: report.evidenceUrls.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, i) => TappableImagePreview(
                            onTap: () => ImagePreviewDialog.showNetwork(
                              context,
                              report.evidenceUrls[i],
                              title: 'Bukti penggunaan dana ${i + 1}',
                            ),
                            child: SizedBox(
                              width: 90,
                              child: CampaignCover(
                                url: report.evidenceUrls[i],
                                height: 90,
                                radius: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdatesSection extends StatelessWidget {
  const _UpdatesSection({required this.updates});

  final List<CampaignUpdate> updates;

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Kabar Terbaru',
      child: Column(
        children: [
          for (final u in updates)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatDate(u.createdAt),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    u.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(u.content),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
