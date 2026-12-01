import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsbisa/widgets/refresh_visible_page.dart';

class TestPage extends StatefulWidget {
  const TestPage({super.key, required this.onRefresh, this.active = true});
  final VoidCallback onRefresh;
  final bool active;

  @override
  State<TestPage> createState() => _TestPageState();
}

class _TestPageState extends State<TestPage> with RefreshVisiblePage<TestPage> {
  @override
  bool get activeForRefresh => widget.active;

  @override
  Future<void> refreshVisibleData() async => widget.onRefresh();

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('Data'));
}

void main() {
  testWidgets(
    'Idle pages do not poll and returning to a route refreshes once',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      var reads = 0;
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [dataRouteObserver],
          home: TestPage(onRefresh: () => reads++),
        ),
      );
      await tester.pump(const Duration(minutes: 2));
      expect(reads, 0);
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(reads, 0);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(reads, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('App resume refreshes the active tab only', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var reads = 0;
    await tester.pumpWidget(
      MaterialApp(home: TestPage(onRefresh: () => reads++)),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(reads, 1);
    await tester.pumpWidget(
      MaterialApp(home: TestPage(active: false, onRefresh: () => reads++)),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(reads, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
