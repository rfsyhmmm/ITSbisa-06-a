import 'dart:async';

import 'package:flutter/widgets.dart';

/// Reads fresh data while the page is visible and when the app resumes.
mixin RefreshVisiblePage<T extends StatefulWidget> on State<T> {
  late final AppLifecycleListener _lifecycle;
  Timer? _refreshTimer;
  bool _refreshing = false;

  bool get activeForRefresh => true;
  Future<void> refreshVisibleData();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshIfVisible);
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshIfVisible(),
    );
  }

  Future<void> _refreshIfVisible() async {
    if (!mounted ||
        _refreshing ||
        !activeForRefresh ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _refreshing = true;
    try {
      await refreshVisibleData();
    } catch (_) {
      // The page's FutureBuilder presents the read error and retry action.
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }
}
