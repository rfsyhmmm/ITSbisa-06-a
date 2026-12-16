import 'package:flutter/material.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/routes/main_tab_navigation.dart';
import 'package:itsbisa/screens/not_found_page.dart';
import 'package:itsbisa/theme/app_theme.dart';
import 'package:itsbisa/widgets/route_depth.dart';

/// Akar aplikasi: tema dan daftar rute diatur di sini.
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ITSbisa',
      navigatorObservers: [dataRouteObserver, routeDepthObserver],
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: (_, child) => MainTabNavigation(child: child!),
      initialRoute: AppRoutes.splash,
      routes: AppRoutes.routes,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      // Rute salah ketik, atau rute yang datanya (arguments) tidak sesuai,
      // menampilkan halaman ini, bukan error merah.
      onUnknownRoute: (settings) => MaterialPageRoute(
        settings: settings,
        builder: (_) => NotFoundPage(routeName: settings.name),
      ),
    );
  }
}
