import 'package:flutter/material.dart';

/// Lets a pushed route return to a tab in the existing main shell.
class MainTabNavigation extends StatefulWidget {
  const MainTabNavigation({super.key, required this.child});

  final Widget child;

  static ValueNotifier<int?>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MainTabScope>()?.selection;

  @override
  State<MainTabNavigation> createState() => _MainTabNavigationState();
}

class _MainTabNavigationState extends State<MainTabNavigation> {
  final _selection = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _MainTabScope(selection: _selection, child: widget.child);
}

class _MainTabScope extends InheritedWidget {
  const _MainTabScope({required this.selection, required super.child});

  final ValueNotifier<int?> selection;

  @override
  bool updateShouldNotify(_MainTabScope oldWidget) =>
      selection != oldWidget.selection;
}
