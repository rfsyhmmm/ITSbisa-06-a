import 'package:flutter/material.dart';

import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/routes/main_tab_navigation.dart';
import 'package:itsbisa/screens/donasi/donasi_page.dart';
import 'package:itsbisa/screens/home/home_page.dart';
import 'package:itsbisa/screens/profil/profil_page.dart';
import 'package:itsbisa/screens/riwayat/riwayat_page.dart';
import 'package:itsbisa/widgets/campaign_shortcut_fab.dart';

/// Halaman utama setelah login, berisi menu bawah (bottom navigation):
/// Home, Donasi, Riwayat, Profil (sesuai Figma).
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  String _donasiQuery = '';
  bool _shortcutOpen = false;
  ValueNotifier<int?>? _tabRequest;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final request = MainTabNavigation.of(context);
    if (_tabRequest == request) return;
    _tabRequest?.removeListener(_selectRequestedTab);
    _tabRequest = request;
    _tabRequest?.addListener(_selectRequestedTab);
  }

  @override
  void dispose() {
    _tabRequest?.removeListener(_selectRequestedTab);
    super.dispose();
  }

  // Pindah tab selalu menutup menu shortcut.
  void _openTab(int index) => setState(() {
    _index = index;
    _shortcutOpen = false;
  });

  void _selectRequestedTab() {
    final index = _tabRequest?.value;
    if (index != null) _openTab(index);
  }

  void _searchFromHome(String query) => setState(() {
    _donasiQuery = query;
    _index = 1;
    _shortcutOpen = false;
  });

  void _setShortcutOpen(bool open) {
    if (!mounted || _shortcutOpen == open) return;
    setState(() => _shortcutOpen = open);
  }

  /// Tutup menu dulu, lalu buka form Informasi Kampanye yang sudah ada.
  /// Bantuan Barang memakai `arguments: 'goods'` (lihat SubmitCampaignPage);
  /// Bantuan Dana tanpa argumen. MainShell tetap di bawah rute form, jadi
  /// posisi scroll Home terjaga dan menu sudah tertutup saat kembali.
  void _openSubmitCampaign({required bool goods}) {
    _setShortcutOpen(false);
    Navigator.pushNamed(
      context,
      AppRoutes.submitCampaign,
      arguments: goods ? 'goods' : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(
        active: _index == 0,
        onOpenDonasiTab: () => _openTab(1),
        onSearch: _searchFromHome,
      ),
      DonasiPage(active: _index == 1, initialQuery: _donasiQuery),
      RiwayatPage(active: _index == 2),
      ProfilPage(active: _index == 3, onBack: () => _openTab(0)),
    ];

    final scaffold = Scaffold(
      // IndexedStack menjaga posisi scroll tiap tab saat berpindah.
      body: Stack(
        fit: StackFit.expand,
        children: [
          IndexedStack(index: _index, children: pages),
          // Shortcut Ajukan Kampanye hanya di tab Home, di atas navbar.
          if (_index == 0)
            Positioned.fill(
              child: CampaignShortcutFab(
                open: _shortcutOpen,
                onToggle: () => _setShortcutOpen(!_shortcutOpen),
                onClose: () => _setShortcutOpen(false),
                onSelectMoney: () => _openSubmitCampaign(goods: false),
                onSelectGoods: () => _openSubmitCampaign(goods: true),
              ),
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        indicatorColor: Colors.transparent,
        elevation: 0,
        onDestinationSelected: _openTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Donasi',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person_outline),
            label: 'Profil',
          ),
        ],
      ),
    );

    return PopScope(
      canPop: _index == 0 && !_shortcutOpen,
      onPopInvokedWithResult: _onBack,
      child: scaffold,
    );
  }

  /// Tombol back Android: dari tab Donasi, Riwayat, atau Profil kembali ke
  /// Home dulu. Baru keluar aplikasi kalau back ditekan saat di Home.
  /// Kalau menu shortcut Home terbuka, back menutup menu terlebih dahulu.
  void _onBack(bool didPop, Object? result) {
    if (didPop) return;
    if (_shortcutOpen) {
      _setShortcutOpen(false);
    } else {
      _openTab(0);
    }
  }
}
