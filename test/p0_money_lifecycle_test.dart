import 'package:flutter_test/flutter_test.dart';
import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/services/donation_service.dart';

void main() {
  Campaign makeCampaign({
    String campaignType = 'money',
    String status = CampaignStatus.active,
    int targetAmount = 1000000,
    int collectedAmount = 250000,
    DateTime? deadline,
  }) => Campaign(
    id: 'camp-1',
    title: 'Bantu Mahasiswa ITS',
    organizer: 'BEM ITS',
    category: 'Pendidikan',
    targetAmount: targetAmount,
    collectedAmount: collectedAmount,
    daysLeft: 10,
    status: status,
    deadline: deadline,
    campaignType: campaignType,
  );

  group('Evaluation #1 — Campaign delisting & acceptsDonation (P0-4)', () {
    test('active money campaign before deadline and below target accepts donation', () {
      final campaign = makeCampaign(
        status: CampaignStatus.active,
        targetAmount: 1000000,
        collectedAmount: 500000,
        deadline: DateTime.now().add(const Duration(days: 5)),
      );

      expect(campaign.isActive, isTrue);
      expect(campaign.isExpired, isFalse);
      expect(campaign.isTargetReached, isFalse);
      expect(campaign.isDelisted, isFalse);
      expect(campaign.acceptsDonation, isTrue);
    });

    test('delists and rejects donation when collectedAmount >= targetAmount', () {
      final future = DateTime.now().add(const Duration(days: 5));

      final exactTarget = makeCampaign(
        targetAmount: 1000000,
        collectedAmount: 1000000,
        deadline: future,
      );
      expect(exactTarget.isTargetReached, isTrue);
      expect(exactTarget.isDelisted, isTrue);
      expect(exactTarget.acceptsDonation, isFalse);

      final overTarget = makeCampaign(
        targetAmount: 1000000,
        collectedAmount: 1200000,
        deadline: future,
      );
      expect(overTarget.isTargetReached, isTrue);
      expect(overTarget.isDelisted, isTrue);
      expect(overTarget.acceptsDonation, isFalse);
    });

    test('delists and rejects donation when deadline <= now', () {
      final expired = makeCampaign(
        targetAmount: 1000000,
        collectedAmount: 100000,
        deadline: DateTime.now().subtract(const Duration(seconds: 5)),
      );

      expect(expired.isExpired, isTrue);
      expect(expired.isTargetReached, isFalse);
      expect(expired.isDelisted, isTrue);
      expect(expired.acceptsDonation, isFalse);
    });

    test('delists and rejects donation for all non-active statuses', () {
      final future = DateTime.now().add(const Duration(days: 5));
      const nonActiveStatuses = [
        CampaignStatus.draft,
        CampaignStatus.pendingReview,
        CampaignStatus.rejected,
        CampaignStatus.completed,
        CampaignStatus.disbursed,
        CampaignStatus.reported,
      ];

      for (final status in nonActiveStatuses) {
        final campaign = makeCampaign(
          status: status,
          targetAmount: 1000000,
          collectedAmount: 100000,
          deadline: future,
        );

        expect(campaign.isActive, isFalse, reason: 'status=$status');
        expect(campaign.isDelisted, isTrue, reason: 'status=$status');
        expect(campaign.acceptsDonation, isFalse, reason: 'status=$status');
      }
    });

    test('goods campaign never marks isTargetReached and respects isExpired', () {
      final activeGoods = makeCampaign(
        campaignType: 'goods',
        status: CampaignStatus.active,
        targetAmount: 100,
        collectedAmount: 200,
        deadline: DateTime.now().add(const Duration(days: 3)),
      );

      expect(activeGoods.isMoney, isFalse);
      expect(activeGoods.isTargetReached, isFalse);
      expect(activeGoods.isExpired, isFalse);
      expect(activeGoods.isDelisted, isFalse);
      expect(activeGoods.acceptsDonation, isFalse);

      final expiredGoods = makeCampaign(
        campaignType: 'goods',
        status: CampaignStatus.active,
        targetAmount: 100,
        collectedAmount: 0,
        deadline: DateTime.now().subtract(const Duration(minutes: 1)),
      );

      expect(expiredGoods.isTargetReached, isFalse);
      expect(expiredGoods.isExpired, isTrue);
      expect(expiredGoods.isDelisted, isTrue);
      expect(expiredGoods.acceptsDonation, isFalse);
    });
  });

  group('Evaluation #11 — FundReport & calculateRemainingReportable (P0-5)', () {
    FundReport makeReport(int totalUsed, {String id = 'rep-1'}) => FundReport(
      id: id,
      description: 'Penggunaan dana tahap 1',
      totalUsed: totalUsed,
      evidenceUrls: const ['https://example.com/nota.jpg'],
    );

    test('disbursed Rp700.000 -> report Rp500.000 leaves Rp200.000', () {
      final remaining = calculateRemainingReportable(
        disbursedAmount: 700000,
        reports: [makeReport(500000, id: 'rep-1')],
      );

      expect(remaining, 200000);
    });

    test('disbursed Rp700.000 -> reports Rp500.000 + Rp200.000 leaves Rp0', () {
      final remaining = calculateRemainingReportable(
        disbursedAmount: 700000,
        reports: [
          makeReport(500000, id: 'rep-1'),
          makeReport(200000, id: 'rep-2'),
        ],
      );

      expect(remaining, 0);
    });

    test('returns full disbursedAmount when there are no reports yet', () {
      final remaining = calculateRemainingReportable(
        disbursedAmount: 700000,
        reports: const [],
      );

      expect(remaining, 700000);
    });

    test('clamps safely to 0 when over-reported or disbursedAmount <= 0', () {
      expect(
        calculateRemainingReportable(
          disbursedAmount: 700000,
          reports: [
            makeReport(500000, id: 'rep-1'),
            makeReport(350000, id: 'rep-2'),
          ],
        ),
        0,
      );

      expect(
        calculateRemainingReportable(
          disbursedAmount: 0,
          reports: const [],
        ),
        0,
      );

      expect(
        calculateRemainingReportable(
          disbursedAmount: -50000,
          reports: [makeReport(10000)],
        ),
        0,
      );
    });
  });

  group('Evaluation #12 — CampaignFundSummary lifecycle states (P0-6)', () {
    test('fromMap parses numeric strings, ints, and timestamps accurately', () {
      final fromStrings = CampaignFundSummary.fromMap({
        'campaign_id': 'camp-str',
        'campaign_status': 'disbursed',
        'collected_amount': '700000',
        'disbursed_amount': '700000',
        'disbursed_at': '2026-06-10T08:30:00Z',
        'total_reported': '500000',
        'remaining_unreported': '200000',
        'report_count': '1',
      });

      expect(fromStrings.campaignId, 'camp-str');
      expect(fromStrings.campaignStatus, 'disbursed');
      expect(fromStrings.collectedAmount, 700000);
      expect(fromStrings.disbursedAmount, 700000);
      expect(fromStrings.disbursedAt?.toUtc(), DateTime.utc(2026, 6, 10, 8, 30));
      expect(fromStrings.totalReported, 500000);
      expect(fromStrings.remainingUnreported, 200000);
      expect(fromStrings.reportCount, 1);

      final fromInts = CampaignFundSummary.fromMap({
        'campaign_id': 'camp-int',
        'campaign_status': 'reported',
        'collected_amount': 700000,
        'disbursed_amount': 700000,
        'disbursed_at': null,
        'total_reported': 700000,
        'remaining_unreported': 0,
        'report_count': 2,
      });

      expect(fromInts.collectedAmount, 700000);
      expect(fromInts.disbursedAmount, 700000);
      expect(fromInts.disbursedAt, isNull);
      expect(fromInts.totalReported, 700000);
      expect(fromInts.remainingUnreported, 0);
      expect(fromInts.reportCount, 2);
    });

    test('completed (not yet disbursed) state flags', () {
      const summary = CampaignFundSummary(
        campaignId: 'camp-1',
        campaignStatus: CampaignStatus.completed,
        collectedAmount: 700000,
        disbursedAmount: 0,
        totalReported: 0,
        remainingUnreported: 0,
        reportCount: 0,
      );

      expect(summary.isDisbursed, isFalse);
      expect(summary.hasRemainingToReport, isFalse);
      expect(summary.isFullyReported, isFalse);
    });

    test('disbursed with 0 reports has remaining to report and is not fully reported', () {
      const summary = CampaignFundSummary(
        campaignId: 'camp-1',
        campaignStatus: CampaignStatus.disbursed,
        collectedAmount: 700000,
        disbursedAmount: 700000,
        totalReported: 0,
        remainingUnreported: 700000,
        reportCount: 0,
      );

      expect(summary.isDisbursed, isTrue);
      expect(summary.hasRemainingToReport, isTrue);
      expect(summary.isFullyReported, isFalse);
    });

    test('partially reported 500k of 700k still has remaining to report', () {
      const summary = CampaignFundSummary(
        campaignId: 'camp-1',
        campaignStatus: CampaignStatus.disbursed,
        collectedAmount: 700000,
        disbursedAmount: 700000,
        totalReported: 500000,
        remainingUnreported: 200000,
        reportCount: 1,
      );

      expect(summary.isDisbursed, isTrue);
      expect(summary.hasRemainingToReport, isTrue);
      expect(summary.isFullyReported, isFalse);
    });

    test('fully reported 700k of 700k is marked fully reported with no remaining', () {
      const summary = CampaignFundSummary(
        campaignId: 'camp-1',
        campaignStatus: CampaignStatus.reported,
        collectedAmount: 700000,
        disbursedAmount: 700000,
        totalReported: 700000,
        remainingUnreported: 0,
        reportCount: 2,
      );

      expect(summary.isDisbursed, isTrue);
      expect(summary.hasRemainingToReport, isFalse);
      expect(summary.isFullyReported, isTrue);
    });
  });

  group('Evaluation #2/#3 — CancelDonationResult (P0-3)', () {
    test('uses zero defaults for optional counters', () {
      const result = CancelDonationResult(result: 'cancelled');

      expect(result.result, 'cancelled');
      expect(result.processed, 0);
      expect(result.cancelled, 0);
      expect(result.settled, 0);
      expect(result.manualReview, 0);
    });

    test('stores explicit field values for bulk cancellation summary', () {
      const result = CancelDonationResult(
        result: 'bulk_processed',
        processed: 5,
        cancelled: 3,
        settled: 1,
        manualReview: 1,
      );

      expect(result.result, 'bulk_processed');
      expect(result.processed, 5);
      expect(result.cancelled, 3);
      expect(result.settled, 1);
      expect(result.manualReview, 1);
    });
  });
}
