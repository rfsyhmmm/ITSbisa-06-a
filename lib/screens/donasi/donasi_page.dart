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
  late Future<(List<Campaign>, Map<String, GoodsNeed>)> _future = _load();

  List<String> get _selectedStatuses => switch (_statusFilter) {
    'closed' => const [
      CampaignStatus.completed,
      CampaignStatus.disbursed,
      CampaignStatus.reported,
    ],
    'all' => const [
      CampaignStatus.active,
      CampaignStatus.completed,
      CampaignStatus.disbursed,
      CampaignStatus.reported,
    ],
    _ => const [CampaignStatus.active],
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

  Future<(List<Campaign>, Map<String, GoodsNeed>)> _load() async {
    final items = await CampaignService.fetchExploreCampaigns(
      search: _query,
      categoryId: _categoryId,
      campaignType: _typeFilter,
      statuses: _selectedStatuses,
      limit: 50,
    );
    final goodsIds = [
      for (final c in items)
        if (!c.isMoney) c.id,
    ];
    final needs = await CampaignService.fetchPrimaryGoodsNeeds(goodsIds);
    return (items, needs);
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
          children: [
            _StatusFilterChips(
              value: _statusFilter,
              onChanged: (status) {
                setState(() => _statusFilter = status);
                _reload();
              },
            ),
            const SizedBox(height: 8),
            _TypeFilterChips(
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
        FutureBuilder<(List<Campaign>, Map<String, GoodsNeed>)>(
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
            final (items, goodsNeeds) = snap.data!;
            final money = [
              for (final c in items)
                if (c.isMoney) c,
            ];
            final goods = [
              for (final c in items)
                if (!c.isMoney) c,
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                if (searching || items.isEmpty) ...[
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

class _StatusFilterChips extends StatelessWidget {
  const _StatusFilterChips({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static const _options = [
    ('active', 'Aktif'),
    ('closed', 'Selesai & Laporan'),
    ('all', 'Semua'),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (key, label) in _options)
            _ExploreChoiceChip(
              label: label,
              selected: value == key,
              onTap: () => onChanged(key),
            ),
        ],
      ),
    );
  }
}

class _TypeFilterChips extends StatelessWidget {
  const _TypeFilterChips({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static const _options = [
    ('all', 'Semua'),
    ('money', 'Dana'),
    ('goods', 'Barang'),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      children: [
        for (final (key, label) in _options)
          _ExploreChoiceChip(
            label: label,
            selected: value == key,
            onTap: () => onChanged(key),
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
