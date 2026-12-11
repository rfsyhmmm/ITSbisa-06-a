import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:itsbisa/models/badge.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/profil/badges_page.dart';
import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/widgets/its_ui.dart';

void main() {
  group('BadgeItem & BadgesOverview', () {
    test('calculates progress for money_count, goods_count, and total_count', () {
      const moneyBadge = BadgeItem(
        id: 'b-money',
        slug: 'donatur-dana-5',
        name: 'Dermawan Dana',
        metricType: BadgeMetricType.moneyCount,
        threshold: 5,
      );
      const goodsBadge = BadgeItem(
        id: 'b-goods',
        slug: 'donatur-barang-2',
        name: 'Berbagi Barang',
        metricType: BadgeMetricType.goodsCount,
        threshold: 2,
      );
      const totalBadge = BadgeItem(
        id: 'b-total',
        slug: 'peduli-10',
        name: 'Sahabat Peduli',
        metricType: BadgeMetricType.totalCount,
        threshold: 10,
      );

      expect(moneyBadge.currentProgress(moneyCount: 3, goodsCount: 1), 3);
      expect(
        moneyBadge.progressRatio(moneyCount: 3, goodsCount: 1),
        closeTo(0.6, 0.001),
      );
      expect(
        moneyBadge.progressSummary(moneyCount: 3, goodsCount: 1),
        '3 dari 5 donasi dana berhasil',
      );

      expect(goodsBadge.currentProgress(moneyCount: 3, goodsCount: 1), 1);
      expect(
        goodsBadge.progressSummary(moneyCount: 3, goodsCount: 1),
        '1 dari 2 donasi barang diterima',
      );

      expect(totalBadge.currentProgress(moneyCount: 3, goodsCount: 1), 4);
      expect(
        totalBadge.progressSummary(moneyCount: 3, goodsCount: 1),
        '4 dari 10 donasi berhasil',
      );
    });

    test('selects closest unearned badge as nextBadge and skips earned badges', () {
      final earned = BadgeItem(
        id: 'b1',
        slug: 'first',
        name: 'Donasi Pertama',
        metricType: BadgeMetricType.totalCount,
        threshold: 1,
        awardedAt: DateTime(2026, 11, 10),
      );
      const closer = BadgeItem(
        id: 'b2',
        slug: 'money-5',
        name: 'Dermawan',
        metricType: BadgeMetricType.moneyCount,
        threshold: 5,
      );
      const farther = BadgeItem(
        id: 'b3',
        slug: 'total-10',
        name: 'Pahlawan ITS',
        metricType: BadgeMetricType.totalCount,
        threshold: 10,
      );

      final overview = BadgesOverview(
        badges: [earned, farther, closer],
        moneyDonationCount: 3,
        goodsDonationCount: 1,
      );

      expect(overview.earnedBadges.length, 1);
      expect(overview.lockedBadges.length, 2);
      expect(overview.allEarned, isFalse);
      expect(overview.nextBadge?.id, 'b2');
    });

    test('reports allEarned when every active badge is earned', () {
      final overview = BadgesOverview(
        badges: [
          BadgeItem(
            id: 'b1',
            slug: 'first',
            name: 'Donasi Pertama',
            metricType: BadgeMetricType.totalCount,
            threshold: 1,
            awardedAt: DateTime(2026, 11, 10),
          ),
        ],
        moneyDonationCount: 2,
        goodsDonationCount: 0,
      );

      expect(overview.allEarned, isTrue);
      expect(overview.nextBadge, isNull);
    });
  });

  group('BadgesPage widget states', () {
    testWidgets('shows loading state while fetching badges', (tester) async {
      final completer = Completer<BadgesOverview>();

      await tester.pumpWidget(
        MaterialApp(
          home: BadgesPage(onLoadBadges: () => completer.future),
        ),
      );

      expect(find.text('Detail Lencana'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Memuat lencana Anda...'), findsOneWidget);

      completer.complete(
        const BadgesOverview(
          badges: [],
          moneyDonationCount: 0,
          goodsDonationCount: 0,
        ),
      );
      await tester.pumpAndSettle();
    });

    testWidgets('shows the default detail when the catalog is empty', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: BadgesPage(
            onLoadBadges: () async => const BadgesOverview(
              badges: [],
              moneyDonationCount: 0,
              goodsDonationCount: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('LENCANA DONATUR'), findsOneWidget);
      expect(find.text('Partisipasi yang bermakna'), findsOneWidget);
      expect(find.text('Cara memperoleh'), findsOneWidget);
      expect(find.text('Yang dihitung'), findsOneWidget);
      expect(find.text('Koleksi Anda'), findsOneWidget);
      expect(find.textContaining('Setiap jenis lencana diberikan'), findsOneWidget);
    });

    testWidgets('shows error state and retries successfully', (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: BadgesPage(
            onLoadBadges: () async {
              attempts++;
              if (attempts == 1) {
                throw const ItsbisaException('Gagal memuat lencana');
              }
              return const BadgesOverview(
                badges: [
                  BadgeItem(
                    id: 'b1',
                    slug: 'first',
                    name: 'Langkah Pertama',
                    description: 'Selesaikan donasi pertama Anda.',
                    metricType: BadgeMetricType.totalCount,
                    threshold: 1,
                  ),
                ],
                moneyDonationCount: 0,
                goodsDonationCount: 0,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gagal memuat lencana'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);

      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text('Yang dihitung'), findsOneWidget);
      expect(find.text('Langkah Pertama'), findsNothing);
      expect(find.textContaining('Setiap jenis lencana diberikan'), findsOneWidget);
    });

    testWidgets('collection contains only earned badges and hides Yang dihitung', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1200);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final overview = BadgesOverview(
        badges: [
          BadgeItem(
            id: 'b1',
            slug: 'first',
            name: 'Donatur Pemula',
            description: 'Selesaikan 1 donasi pertama Anda.',
            metricType: BadgeMetricType.totalCount,
            threshold: 1,
            awardedAt: DateTime(2026, 11, 20),
          ),
          const BadgeItem(
            id: 'b2',
            slug: 'total-5',
            name: 'Sahabat Peduli',
            description: 'Selesaikan 5 donasi berhasil.',
            metricType: BadgeMetricType.totalCount,
            threshold: 5,
          ),
          BadgeItem(
            id: 'b3',
            slug: 'barang-pertama',
            name: 'Donasi Barang Pertama',
            metricType: BadgeMetricType.goodsCount,
            threshold: 1,
            awardedAt: DateTime(2026, 11, 21),
          ),
        ],
        moneyDonationCount: 2,
        goodsDonationCount: 1,
      );

      await tester.pumpWidget(
        MaterialApp(home: BadgesPage(onLoadBadges: () async => overview)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Yang dihitung'), findsNothing);
      final collection = find.ancestor(
        of: find.text('Koleksi Anda'),
        matching: find.byType(InfoCard),
      );
      expect(
        find.descendant(of: collection, matching: find.text('Donatur Pemula')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: collection,
          matching: find.text('Donasi Barang Pertama'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: collection, matching: find.text('Sahabat Peduli')),
        findsNothing,
      );
      expect(find.textContaining('Diperoleh '), findsNothing);
      expect(find.text('Diperoleh'), findsNWidgets(2));
    });

    testWidgets('refresh moves a newly earned badge into the collection', (
      tester,
    ) async {
      const badge = BadgeItem(
        id: 'b1',
        slug: 'first',
        name: 'Donatur Pemula',
        metricType: BadgeMetricType.totalCount,
        threshold: 1,
      );
      var hasEarnedBadge = false;

      await tester.pumpWidget(
        MaterialApp(
          home: BadgesPage(
            onLoadBadges: () async => BadgesOverview(
              badges: [
                hasEarnedBadge
                    ? badge.copyWith(awardedAt: DateTime(2026, 11, 20))
                    : badge,
              ],
              moneyDonationCount: hasEarnedBadge ? 1 : 0,
              goodsDonationCount: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Yang dihitung'), findsOneWidget);
      expect(find.text('Donatur Pemula'), findsNothing);

      hasEarnedBadge = true;
      await tester.drag(find.byType(ListView), const Offset(0, 360));
      await tester.pumpAndSettle();

      expect(find.text('Yang dihitung'), findsNothing);
      expect(find.text('Donatur Pemula'), findsOneWidget);
    });

    testWidgets('renders the bundled first money donation badge', (
      tester,
    ) async {
      const assetPath = 'assets/images/badge_first_money_donation.png';
      final asset = await tester.runAsync(() => rootBundle.load(assetPath));
      expect(asset?.lengthInBytes, greaterThan(0));
      final overview = BadgesOverview(
        badges: [
          BadgeItem(
            id: 'b-money-first',
            slug: 'donasi-dana-pertama',
            name: 'Donasi Dana Pertama',
            iconPath: assetPath,
            metricType: BadgeMetricType.moneyCount,
            threshold: 1,
            awardedAt: DateTime(2026, 11, 20),
          ),
        ],
        moneyDonationCount: 1,
        goodsDonationCount: 0,
      );

      await tester.pumpWidget(
        MaterialApp(home: BadgesPage(onLoadBadges: () async => overview)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Donasi Dana Pertama'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image && widget.image == const AssetImage(assetPath),
        ),
        findsOneWidget,
      );
    });

    testWidgets('return action remains reachable on a small screen', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 500);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.pushNamed(context, AppRoutes.badges),
                child: const Text('Lihat Lencana'),
              ),
            ),
          ),
          routes: {
            AppRoutes.badges: (_) => BadgesPage(
              onLoadBadges: () async => const BadgesOverview(
                badges: [],
                moneyDonationCount: 0,
                goodsDonationCount: 0,
              ),
            ),
          },
        ),
      );
      await tester.tap(find.text('Lihat Lencana'));
      await tester.pumpAndSettle();
      expect(find.text('Detail Lencana'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final button = find.text('Kembali ke Koleksi');
      await tester.scrollUntilVisible(button, 150);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Lihat Lencana'), findsOneWidget);
    });

    test('AppRoutes.badges constant matches /profil/lencana', () {
      expect(AppRoutes.badges, '/profil/lencana');
    });
  });
}
