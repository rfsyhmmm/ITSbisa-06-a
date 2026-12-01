import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final dataRouteObserver = RouteObserver<ModalRoute<dynamic>>();

/// Reads fresh data while the page is visible and when the app resumes.
mixin RefreshVisiblePage<T extends StatefulWidget> on State<T>
    implements RouteAware {
  late final AppLifecycleListener _lifecycle;
  Timer? _debounce;
  RealtimeChannel? _channel;
  ModalRoute<dynamic>? _route;
  bool _visible = true;
  bool _again = false;
  bool _refreshing = false;

  bool get activeForRefresh => true;
  List<String> get refreshTables => const ['campaigns'];
  Map<String, String> get refreshRowFilters => const {};
  Future<void> refreshVisibleData();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _connect();
        _refreshIfVisible();
      },
      onPause: _disconnect,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route != route) {
      dataRouteObserver.unsubscribe(this);
      _route = route;
      if (route != null) dataRouteObserver.subscribe(this, route);
    }
    _connect();
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (activeForRefresh) {
      _connect();
    } else {
      _disconnect();
    }
  }

  void _connect() {
    if (!mounted || !_visible || !activeForRefresh || _channel != null) return;
    SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return;
    }
    final channel = client.channel('page-${identityHashCode(this)}');
    _channel = channel;
    for (final table in refreshTables) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        filter: refreshRowFilters[table] == null
            ? null
            : PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'id',
                value: refreshRowFilters[table]!,
              ),
        callback: (_) {
          _debounce?.cancel();
          _debounce = Timer(
            const Duration(milliseconds: 500),
            _refreshIfVisible,
          );
        },
      );
    }
    channel.subscribe((status, error) {
      if (status == RealtimeSubscribeStatus.subscribed && _channel == channel) {
        _refreshIfVisible();
      }
    });
  }

  void _disconnect() {
    _debounce?.cancel();
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
  }

  @override
  void didPush() {
    _visible = true;
    _connect();
  }

  @override
  void didPushNext() {
    _visible = false;
    _disconnect();
  }

  @override
  void didPopNext() {
    _visible = true;
    _connect();
    _refreshIfVisible();
  }

  @override
  void didPop() {
    _visible = false;
    _disconnect();
  }

  Future<void> _refreshIfVisible() async {
    if (!mounted ||
        !_visible ||
        !activeForRefresh ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (_refreshing) {
      _again = true;
      return;
    }
    _refreshing = true;
    try {
      await refreshVisibleData();
    } catch (_) {
      // The page's FutureBuilder presents the read error and retry action.
    } finally {
      _refreshing = false;
      if (_again && mounted) {
        _again = false;
        unawaited(_refreshIfVisible());
      }
    }
  }

  @override
  void dispose() {
    dataRouteObserver.unsubscribe(this);
    _disconnect();
    _lifecycle.dispose();
    super.dispose();
  }
}
