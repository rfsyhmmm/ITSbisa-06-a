import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/campaign_cover.dart';

class UrgentCampaigns extends StatelessWidget {
  const UrgentCampaigns({
    super.key,
    required this.campaigns,
    required this.loading,
    required this.onOpen,
  });

  final List<Campaign> campaigns;
  final bool loading;
  final ValueChanged<Campaign> onOpen;

  @override
  Widget build(BuildContext context) {
    if (campaigns.isEmpty) {
      return SizedBox(
        height: loading ? 160 : 80,
        child: Center(
          child: loading
              ? const CircularProgressIndicator()
              : const Text(
                  'Belum ada kampanye mendesak.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // Leave 32 pixels for a preview after the gap between banners.
        final viewport = constraints.maxWidth - 20;
        final fraction = campaigns.length == 1 || viewport <= 64
            ? 1.0
            : 1 - 32 / viewport;
        return _Pager(
          key: ValueKey((campaigns.length, fraction)),
          fraction: fraction,
          campaigns: campaigns,
          onOpen: onOpen,
        );
      },
    );
  }
}

class _Pager extends StatefulWidget {
  const _Pager({
    super.key,
    required this.fraction,
    required this.campaigns,
    required this.onOpen,
  });

  final double fraction;
  final List<Campaign> campaigns;
  final ValueChanged<Campaign> onOpen;

  @override
  State<_Pager> createState() => _PagerState();
}

class _PagerState extends State<_Pager> {
  int _index = 0;
  late final _controller = PageController(
    keepPage: false,
    viewportFraction: widget.fraction,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final campaigns = widget.campaigns;
    final lineHeight = MediaQuery.textScalerOf(context).scale(19) * 26 / 19;
    return Column(
      spacing: 12,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, right: 4),
          child: SizedBox(
            height: 82 + lineHeight * 3,
            child: PageView.builder(
              controller: _controller,
              padEnds: false,
              clipBehavior: Clip.none,
              itemCount: campaigns.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) {
                final campaign = campaigns[index];
                return Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: _Banner(
                    campaign: campaign,
                    onTap: () => widget.onOpen(campaign),
                  ),
                );
              },
            ),
          ),
        ),
        if (campaigns.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 8,
            children: [
              for (var i = 0; i < campaigns.length; i++)
                SvgPicture.asset(
                  i == _index
                      ? 'assets/images/home_selected.svg'
                      : 'assets/images/home_dot.svg',
                ),
            ],
          ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.campaign, required this.onTap});
  final Campaign campaign;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CampaignCover(url: campaign.coverImageUrl, height: 160),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0x80000000), Colors.transparent],
                  ),
                ),
              ),
              Positioned(
                left: 18,
                top: 14,
                right: 12,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 210),
                    child: Text(
                      campaign.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.manrope(
                        fontSize: 19,
                        letterSpacing: 0,
                        height: 26 / 19,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 26,
                left: 0,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 115,
                    minHeight: 32,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.horizontal(
                      right: Radius.circular(6),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x0f0d0d12),
                        blurRadius: 2,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        'Detail',
                        style: GoogleFonts.manrope(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      SvgPicture.asset('assets/images/home_chevron.svg'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
