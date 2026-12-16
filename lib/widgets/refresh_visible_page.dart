import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final dataRouteObserver = RouteObserver<ModalRoute<dynamic>>();

/// Reads fresh data while the page is visible and when the app resumes.
mixin RefreshVisiblePage<T extends StatefulWidget> on State<T>
    implements RouteAware {
  late final AppLifecycleListener _lifecycle;
  Timer? _debounce;
  Timer? _pollTimer;
  Timer? _reconnectTimer;
  RealtimeChannel? _channel;
  ModalRoute<dynamic>? _route;
  bool _visible = true;
  bool _wasActive = true;
  bool _again = false;
  bool _refreshing = false;
  int _channelGeneration = 0;
  int _reconnectAttempts = 0;

  bool get activeForRefresh => true;
  List<String> get refreshTables => const ['campaigns'];
  Map<String, String> get refreshRowFilters => const {};
  Duration? get fallbackPollInterval => null;
  Future<void> refreshVisibleData();

  @override
  void initState() {
    super.initState();
    _wasActive = activeForRefresh;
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
    final active = activeForRefresh;
    final becameActive = active && !_wasActive;
    _wasActive = active;
    if (active) {
      final wasDisconnected = _channel == null;
      _connect();
      if (becameActive && wasDisconnected) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(_refreshIfVisible());
          }
        });
      }
    } else {
      _disconnect();
    }
  }

  void _connect() {
    if (!mounted || !_visible || !activeForRefresh) return;
    final interval = fallbackPollInterval;
    if (interval != null && interval > Duration.zero && _pollTimer == null) {
      _pollTimer = Timer.periodic(interval, (_) {
        unawaited(_refreshIfVisible());
      });
    }
    if (_channel != null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return;
    }
    final channel = client.channel(
      'page-${identityHashCode(this)}-${++_channelGeneration}',
    );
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
      if (_channel != channel) return;
      if (status == RealtimeSubscribeStatus.subscribed) {
        _reconnectAttempts = 0;
        _reconnectTimer?.cancel();
        _reconnectTimer = null;
        unawaited(_refreshIfVisible());
      } else if (status == RealtimeSubscribeStatus.timedOut ||
          status == RealtimeSubscribeStatus.channelError) {
        _scheduleReconnect(channel);
      }
    });
  }

  void _scheduleReconnect(RealtimeChannel failedChannel) {
    if (_channel != failedChannel ||
        !mounted ||
        !_visible ||
        !activeForRefresh) {
      return;
    }
    _channel = null;
    try {
      unawaited(Supabase.instance.client.removeChannel(failedChannel));
    } catch (_) {
      // Ignore teardown errors when Supabase client is unavailable.
    }
    final shift = _reconnectAttempts > 4 ? 4 : _reconnectAttempts;
    final rawBackoff = 3 << shift;
    final backoffSeconds = rawBackoff > 30 ? 30 : rawBackoff;
    _reconnectAttempts++;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: backoffSeconds), () {
      _reconnectTimer = null;
      if (mounted && _visible && activeForRefresh) {
        _connect();
      }
    });
  }

  void _disconnect() {
    _debounce?.cancel();
    _debounce = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempts = 0;
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      try {
        unawaited(Supabase.instance.client.removeChannel(channel));
      } catch (_) {
        // Ignore teardown errors when Supabase client is unavailable.
      }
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
