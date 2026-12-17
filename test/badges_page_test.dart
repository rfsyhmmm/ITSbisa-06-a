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

    test('badge counts as earned as soon as its target is reached', () {
      const combo = BadgeItem(
        id: 'db:combo',
        slug: 'donatur-rutin',
        name: 'Combo x3',
        metricType: BadgeMetricType.moneyCount,
        threshold: 3,
      );

      final before = BadgesOverview.withDonationMilestones(
        catalog: const [combo],
        moneyDonationCount: 2,
        goodsDonationCount: 0,
      );
      final after = BadgesOverview.withDonationMilestones(
        catalog: const [combo],
        moneyDonationCount: 3,
        goodsDonationCount: 0,
      );

      bool earned(BadgesOverview o, String slug) =>
          o.badges.firstWhere((b) => b.slug == slug).isEarned;

      expect(earned(before, 'donatur-rutin'), isFalse);
      expect(earned(after, 'donatur-rutin'), isTrue);
      // Katalog bawaan ikut terbuka saat targetnya tercapai.
      expect(earned(after, 'donasi-dana-pertama'), isTrue);
      expect(earned(after, 'donasi-barang-pertama'), isFalse);
      expect(after.badges.where((b) => b.slug == 'donatur-rutin').length, 1);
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
      expect(_inCollection('Langkah Pertama'), findsNothing);
      expect(find.text('Lencana Terkunci (1)'), findsOneWidget);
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
      expect(_inCollection('Donatur Pemula'), findsNothing);
      expect(find.text('0/1 lencana diperoleh (0%)'), findsOneWidget);

      hasEarnedBadge = true;
      await tester.drag(find.byType(ListView), const Offset(0, 360));
      await tester.pumpAndSettle();

      expect(find.text('Yang dihitung'), findsNothing);
      expect(_inCollection('Donatur Pemula'), findsOneWidget);
      expect(find.text('1/1 lencana diperoleh (100%)'), findsOneWidget);
      expect(find.textContaining('Lencana Terkunci'), findsNothing);
    });

    testWidgets('locked badges show requirement and progress', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: BadgesPage(
            onLoadBadges: () async => const BadgesOverview(
              badges: [
                BadgeItem(
                  id: 'b2',
                  slug: 'donatur-rutin',
                  name: 'Donatur Rutin',
                  description: 'Selesaikan 3 donasi dana yang berhasil dibayar.',
                  metricType: BadgeMetricType.moneyCount,
                  threshold: 3,
                ),
              ],
              moneyDonationCount: 2,
              goodsDonationCount: 0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lencana Terkunci (1)'), findsOneWidget);
      expect(find.text('Donatur Rutin'), findsOneWidget);
      expect(
        find.text('Selesaikan 3 donasi dana yang berhasil dibayar.'),
        findsOneWidget,
      );
      expect(find.text('2 dari 3 donasi dana berhasil'), findsOneWidget);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
      expect(_inCollection('Donatur Rutin'), findsNothing);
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

/// Mencari teks di dalam kartu "Koleksi Anda" saja.
Finder _inCollection(String text) => find.descendant(
  of: find.ancestor(
    of: find.text('Koleksi Anda'),
    matching: find.byType(InfoCard),
  ),
  matching: find.text(text),
);
