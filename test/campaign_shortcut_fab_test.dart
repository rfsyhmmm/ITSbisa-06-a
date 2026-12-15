import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/widgets/campaign_shortcut_fab.dart';

/// Harness yang meniru pemakaian di MainShell: status menu dipegang induk,
/// pilihan menutup menu lalu membuka AppRoutes.submitCampaign.
class _Harness extends StatefulWidget {
  const _Harness();

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  bool open = false;

  void _go({required bool goods}) {
    setState(() => open = false);
    Navigator.pushNamed(
      context,
      AppRoutes.submitCampaign,
      arguments: goods ? 'goods' : null,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [
        ListView(
          children: [
            for (var i = 0; i < 40; i++) ListTile(title: Text('Item $i')),
          ],
        ),
        Positioned.fill(
          child: CampaignShortcutFab(
            open: open,
            onToggle: () => setState(() => open = !open),
            onClose: () => setState(() => open = false),
            onSelectMoney: () => _go(goods: false),
            onSelectGoods: () => _go(goods: true),
          ),
        ),
      ],
    ),
  );
}

void main() {
  late List<Object?> pushedArgs;

  Future<void> pump(WidgetTester tester, {Size size = const Size(400, 800)}) {
    pushedArgs = [];
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        home: const _Harness(),
        onGenerateRoute: (settings) {
          if (settings.name != AppRoutes.submitCampaign) return null;
          pushedArgs.add(settings.arguments);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Scaffold(
              appBar: AppBar(),
              body: Text('form:${settings.arguments ?? 'money'}'),
            ),
          );
        },
      ),
    );
  }

  // Saat tertutup, pilihan tak bisa disentuh (IgnorePointer).
  bool optionsHittable(WidgetTester tester) =>
      tester.any(find.text('Bantuan Dana').hitTestable()) &&
      tester.any(find.text('Bantuan Barang').hitTestable());

  testWidgets('Menu awal tertutup, + membuka, × menutup', (tester) async {
    await pump(tester);
    expect(find.byTooltip('Ajukan Kampanye'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(optionsHittable(tester), isFalse);

    await tester.tap(find.byTooltip('Ajukan Kampanye'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(optionsHittable(tester), isTrue);

    // Dana di atas Barang, keduanya di atas tombol utama.
    final dana = tester.getCenter(find.text('Bantuan Dana')).dy;
    final barang = tester.getCenter(find.text('Bantuan Barang')).dy;
    final main = tester.getCenter(find.byTooltip('Ajukan Kampanye')).dy;
    expect(dana, lessThan(barang));
    expect(barang, lessThan(main));

    await tester.tap(find.byTooltip('Ajukan Kampanye'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(optionsHittable(tester), isFalse);
  });

  testWidgets('Tap di luar menu menutup menu', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Ajukan Kampanye'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(40, 100));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.add), findsOneWidget);
  });

  testWidgets('Saat tertutup, konten di belakang tetap bisa diketuk/scroll', (
    tester,
  ) async {
    await pump(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Item 0'), findsNothing);
  });

  for (final (tapIcon, label) in [(true, 'ikon'), (false, 'teks')]) {
    testWidgets('Bantuan Dana via $label membuka form tanpa argumen', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Ajukan Kampanye'));
      await tester.pumpAndSettle();
      await tester.tap(
        tapIcon
            ? find.byIcon(Icons.volunteer_activism_outlined)
            : find.text('Bantuan Dana'),
      );
      await tester.pumpAndSettle();
      expect(pushedArgs, [null]);
      expect(find.text('form:money'), findsOneWidget);

      // Kembali: menu tertutup, posisi rute tidak menumpuk.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(optionsHittable(tester), isFalse);
    });

    testWidgets('Bantuan Barang via $label membuka form dengan goods', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Ajukan Kampanye'));
      await tester.pumpAndSettle();
      await tester.tap(
        tapIcon
            ? find.byIcon(Icons.inventory_2_outlined)
            : find.text('Bantuan Barang'),
      );
      await tester.pumpAndSettle();
      expect(pushedArgs, ['goods']);
      expect(find.text('form:goods'), findsOneWidget);
    });
  }

  testWidgets('Layar kecil: tidak overflow dan label utuh', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Ajukan Kampanye'));
    await tester.pumpAndSettle();
    final fullWidth = {
      for (final t in ['Bantuan Dana', 'Bantuan Barang'])
        t: tester.getSize(find.text(t)).width,
    };

    tester.view.physicalSize = const Size(320, 480);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final t in fullWidth.keys) {
      final rect = tester.getRect(find.text(t));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.width, fullWidth[t]); // tidak terpotong
    }
  });
}
