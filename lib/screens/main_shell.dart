import 'package:flutter/material.dart';

import 'package:itsbisa/screens/donasi/donasi_page.dart';
import 'package:itsbisa/screens/home/home_page.dart';
import 'package:itsbisa/screens/profil/profil_page.dart';
import 'package:itsbisa/screens/riwayat/riwayat_page.dart';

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

  void _openTab(int index) => setState(() => _index = index);

  void _searchFromHome(String query) => setState(() {
    _donasiQuery = query;
    _index = 1;
  });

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
      body: IndexedStack(index: _index, children: pages),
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
      canPop: _index == 0,
      onPopInvokedWithResult: _onBack,
      child: scaffold,
    );
  }

  /// Tombol back Android: dari tab Donasi, Riwayat, atau Profil kembali ke
  /// Home dulu. Baru keluar aplikasi kalau back ditekan saat di Home.
  void _onBack(bool didPop, Object? result) {
    if (!didPop) _openTab(0);
  }
}
