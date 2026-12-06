import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:itsbisa/models/badge.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/profil/badges_page.dart';
import 'package:itsbisa/services/supabase_errors.dart';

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

      expect(find.text('Lencana'), findsOneWidget);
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

    testWidgets('shows empty state when no active badges exist', (tester) async {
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

      expect(
        find.textContaining('Belum ada lencana yang tersedia saat ini.'),
        findsOneWidget,
      );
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
      expect(find.text('Langkah Pertama'), findsNWidgets(2));
    });

    testWidgets('renders earned badges, locked badges, and next badge progress', (
      tester,
    ) async {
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
        ],
        moneyDonationCount: 2,
        goodsDonationCount: 1,
      );

      await tester.pumpWidget(
        MaterialApp(home: BadgesPage(onLoadBadges: () async => overview)),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 dari 2 lencana diperoleh'), findsOneWidget);
      expect(find.text('PROGRES MENUJU LENCANA BERIKUTNYA'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);
      expect(find.text('3 dari 5 donasi berhasil'), findsNWidgets(2));
      expect(find.text('Kurang 2 lagi'), findsOneWidget);
      expect(find.text('Donatur Pemula'), findsOneWidget);
      expect(find.text('Diperoleh 20 Nov 2026'), findsOneWidget);
      expect(find.text('Diperoleh'), findsOneWidget);
      expect(find.text('Belum diperoleh'), findsOneWidget);
    });

    testWidgets('renders completion state when all badges are earned', (
      tester,
    ) async {
      final overview = BadgesOverview(
        badges: [
          BadgeItem(
            id: 'b1',
            slug: 'first',
            name: 'Donatur Pemula',
            metricType: BadgeMetricType.totalCount,
            threshold: 1,
            awardedAt: DateTime(2026, 11, 20),
          ),
        ],
        moneyDonationCount: 3,
        goodsDonationCount: 2,
      );

      await tester.pumpWidget(
        MaterialApp(home: BadgesPage(onLoadBadges: () async => overview)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Semua lencana telah diperoleh!'), findsOneWidget);
      expect(find.text('PROGRES MENUJU LENCANA BERIKUTNYA'), findsNothing);
    });

    test('AppRoutes.badges constant matches /profil/lencana', () {
      expect(AppRoutes.badges, '/profil/lencana');
    });
  });
}
