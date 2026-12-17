import 'package:itsbisa/widgets/refresh_visible_page.dart';
import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/campaign_explore_lists.dart';
import 'package:itsbisa/widgets/its_ui.dart';

typedef _CampaignGroup = ({String? title, List<Campaign> items});
typedef _ExploreData = ({
  List<_CampaignGroup> groups,
  Map<String, GoodsNeed> goodsNeeds,
});

/// Tab Donasi = Figma S02.02 "Temukan Kampanye" dan S02.03 "Hasil Pencarian" (F03).
class DonasiPage extends StatefulWidget {
  const DonasiPage({super.key, this.initialQuery = '', this.active = true});

  /// Kata kunci dari kolom pencarian di Home.
  final String initialQuery;
  final bool active;

  @override
  State<DonasiPage> createState() => _DonasiPageState();
}

class _DonasiPageState extends State<DonasiPage>
    with RefreshVisiblePage<DonasiPage> {
  @override
  bool get activeForRefresh => widget.active;

  @override
  Future<void> refreshVisibleData() => _reload();

  late final _search = TextEditingController(text: widget.initialQuery);
  late String _query = widget.initialQuery.trim();
  List<CampaignCategory> _categories = const [];
  String? _categoryId;
  String _typeFilter = 'all';
  String _statusFilter = 'active';
  late Future<_ExploreData> _future = _load();

  List<(String?, List<String>)> get _selectedGroups => switch (_statusFilter) {
    'all' => const [
      ('Aktif', [CampaignStatus.active]),
      ('Selesai', [CampaignStatus.completed, CampaignStatus.disbursed]),
      ('Laporan', [CampaignStatus.reported]),
    ],
    'closed' => const [
      (
        null,
        [
          CampaignStatus.completed,
          CampaignStatus.disbursed,
          CampaignStatus.reported,
        ],
      ),
    ],
    _ => const [
      (null, [CampaignStatus.active]),
    ],
  };

  @override
  void initState() {
    super.initState();
    CampaignService.fetchCategories()
        .then((c) {
          if (mounted) setState(() => _categories = c);
        })
        .catchError((_) {});
  }

  @override
  void didUpdateWidget(covariant DonasiPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _reload();
    if (widget.initialQuery != oldWidget.initialQuery) {
      _search.text = widget.initialQuery;
      _submitSearch();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<_ExploreData> _load() async {
    final search = _query;
    final categoryId = _categoryId;
    final campaignType = _typeFilter;
    final groups = <_CampaignGroup>[];
    var remaining = 50;
    for (final (title, statuses) in _selectedGroups) {
      final items = await CampaignService.fetchExploreCampaigns(
        search: search,
        categoryId: categoryId,
        campaignType: campaignType,
        statuses: statuses,
        limit: remaining,
      );
      if (items.isEmpty) continue;
      groups.add((title: title, items: items));
      remaining -= items.length;
      if (remaining == 0) break;
    }
    final goodsIds = [
      for (final group in groups)
        for (final c in group.items)
          if (!c.isMoney) c.id,
    ];
    final needs = await CampaignService.fetchPrimaryGoodsNeeds(goodsIds);
    return (groups: groups, goodsNeeds: needs);
  }

  Future<void> _reload() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  void _submitSearch() {
    _query = _search.text.trim();
    _reload();
  }

  void _clearSearch() {
    _search.clear();
    _submitSearch();
  }

  Future<void> _open(Campaign c, {bool donate = false}) async {
    await Navigator.pushNamed(
      context,
      resolveCampaignCardRoute(c, donate: donate),
      arguments: c,
    );
    if (mounted) _reload();
  }

  Widget _buildCampaignGroup(
    _CampaignGroup group,
    Map<String, GoodsNeed> goodsNeeds,
  ) {
    final money = group.items.where((c) => c.isMoney).toList();
    final goods = group.items.where((c) => !c.isMoney).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (group.title case final title?) ...[
          ItsHeadline(title),
          const SizedBox(height: 12),
        ],
        if (money.isNotEmpty) ...[
          const CampaignListSubheader('Bantuan Dana'),
          const SizedBox(height: 10),
          HorizontalMoneyCampaignList(campaigns: money, onOpen: _open),
          if (goods.isNotEmpty) const SizedBox(height: 20),
        ],
        if (goods.isNotEmpty) ...[
          const CampaignListSubheader('Bantuan Barang'),
          const SizedBox(height: 10),
          VerticalGoodsCampaignList(
            campaigns: goods,
            goodsNeeds: goodsNeeds,
            onOpen: _open,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final searching = _query.isNotEmpty;
    return ItsPage(
      title: searching ? 'Hasil Pencarian' : 'Temukan Kampanye',
      onRefresh: _reload,
      children: [
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _submitSearch(),
          decoration: InputDecoration(
            hintText: 'Cari kampanye atau kebutuhan',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: searching
                ? IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _clearSearch,
                  )
                : null,
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            _ExploreFilterGroup(
              title: 'Status kampanye',
              segments: const [
                ButtonSegment(value: 'all', label: Text('Semua')),
                ButtonSegment(value: 'active', label: Text('Aktif')),
                ButtonSegment(
                  value: 'closed',
                  label: Text('Selesai & Laporan', textAlign: TextAlign.center),
                ),
              ],
              value: _statusFilter,
              onChanged: (status) {
                setState(() => _statusFilter = status);
                _reload();
              },
            ),
            _ExploreFilterGroup(
              title: 'Jenis bantuan',
              segments: const [
                ButtonSegment(value: 'all', label: Text('Semua')),
                ButtonSegment(value: 'money', label: Text('Dana')),
                ButtonSegment(value: 'goods', label: Text('Barang')),
              ],
              value: _typeFilter,
              onChanged: (type) {
                setState(() => _typeFilter = type);
                _reload();
              },
            ),
          ],
        ),
        _CategoryChips(
          categories: _categories,
          selectedId: _categoryId,
          onSelected: (id) {
            setState(() => _categoryId = id);
            _reload();
          },
        ),
        if (searching)
          ItsHeadline(
            'Hasil untuk “$_query”',
            subtitle: 'Kampanye yang sesuai dengan pencarian Anda.',
          ),
        FutureBuilder<_ExploreData>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done && !snap.hasData) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snap.hasError) {
              return ErrorRetry(error: snap.error!, onRetry: _reload);
            }
            final (:groups, :goodsNeeds) = snap.data!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < groups.length; i++) ...[
                  if (i > 0) const SizedBox(height: 24),
                  _buildCampaignGroup(groups[i], goodsNeeds),
                ],
                if (searching || groups.isEmpty) ...[
                  const SizedBox(height: 16),
                  InfoCard(
                    title: 'Belum menemukan yang sesuai?',
                    titleSize: 16,
                    children: [
                      const CardText(
                        'Gunakan kata kunci lain atau jelajahi kategori bantuan.',
                      ),
                      CardButton(
                        label: 'Jelajahi Kampanye',
                        onPressed: _clearSearch,
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<CampaignCategory> categories;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Kategori bantuan',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _ExploreChoiceChip(
                label: 'Semua',
                selected: selectedId == null,
                onTap: () => onSelected(null),
              ),
              for (final c in categories)
                _ExploreChoiceChip(
                  label: c.name,
                  selected: selectedId == c.id,
                  onTap: () => onSelected(c.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ExploreFilterGroup extends StatelessWidget {
  const _ExploreFilterGroup({
    required this.title,
    required this.segments,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final List<ButtonSegment<String>> segments;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelLarge
        ?.copyWith(fontWeight: FontWeight.w600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(title, style: labelStyle?.copyWith(color: AppColors.navy)),
        SegmentedButton<String>(
          segments: segments,
          selected: {value},
          onSelectionChanged: (selection) => onChanged(selection.single),
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
          style: SegmentedButton.styleFrom(
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            selectedBackgroundColor: AppColors.primary,
            selectedForegroundColor: Colors.white,
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            textStyle: labelStyle,
          ),
        ),
      ],
    );
  }
}

class _ExploreChoiceChip extends StatelessWidget {
  const _ExploreChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : AppColors.textPrimary,
        ),
      ),
    );
  }
}
