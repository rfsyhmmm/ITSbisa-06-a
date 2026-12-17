import 'package:flutter/widgets.dart';

/// Mencatat kedalaman setiap rute di tumpukan navigator (rute pertama = 1).
/// Dipakai ItsPage untuk menampilkan tombol "Kembali ke Beranda" pada halaman
/// yang berada jauh dari menu utama, agar pengguna tidak perlu menekan back
/// berkali-kali.
class RouteDepthObserver extends NavigatorObserver {
  final Map<Route<dynamic>, int> _depth = {};

  int depthOf(Route<dynamic>? route) =>
      route == null ? 0 : (_depth[route] ?? 0);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _depth[route] = depthOf(previousRoute) + 1;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) _depth[newRoute] = _depth[oldRoute] ?? 1;
    _depth.remove(oldRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _forget(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _forget(route);

  void _forget(Route<dynamic> route) {
    final removed = _depth.remove(route);
    if (removed == null) return;
    // Rute di atas rute yang dihapus turun satu tingkat.
    _depth.updateAll((_, d) => d > removed ? d - 1 : d);
  }
}

final routeDepthObserver = RouteDepthObserver();
