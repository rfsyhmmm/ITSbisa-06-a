import 'package:flutter_test/flutter_test.dart';
import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';

void main() {
  final referenceNow = DateTime.utc(2026, 6, 15, 12, 0);
  final futureDeadline = referenceNow.add(const Duration(days: 7));
  final pastDeadline = referenceNow.subtract(const Duration(minutes: 1));

  GoodsNeed makeNeed({
    int target = 200,
    int received = 0,
    int accepted = 0,
  }) => GoodsNeed(
    id: 'need-1',
    campaignId: 'camp-1',
    itemName: 'Selimut',
    targetQuantity: target,
    unit: 'buah',
    receivedQuantity: received,
    acceptedQuantity: accepted,
  );

  GoodsOffer makeOffer({
    String id = 'offer-1',
    int quantity = 10,
    String status = GoodsOfferStatus.offered,
    GoodsHandover? handover,
  }) => GoodsOffer(
    id: id,
    campaignId: 'camp-1',
    needId: 'need-1',
    itemName: 'Selimut',
    quantity: quantity,
    unit: 'buah',
    status: status,
    handover: handover,
  );

  const sampleHandover = GoodsHandover(location: 'Posko ITS Sukolilo');

  group('GoodsNeed quota calculations (P0-1 / #15)', () {
    test('computes committedQuantity, remaining, remainingForApproval, flags', () {
      final need = makeNeed(target: 200, received: 50, accepted: 70);

      expect(need.committedQuantity, 120);
      expect(need.remaining, 150);
      expect(need.remainingForApproval, 80);
      expect(need.isTargetFulfilled, isFalse);
      expect(need.isQuotaFull, isFalse);
    });

    test('distinguishes quota full (accepted) vs target fulfilled (received)', () {
      final acceptedFull = makeNeed(target: 200, received: 0, accepted: 200);
      expect(acceptedFull.committedQuantity, 200);
      expect(acceptedFull.remainingForApproval, 0);
      expect(acceptedFull.remaining, 200);
      expect(acceptedFull.isQuotaFull, isTrue);
      expect(acceptedFull.isTargetFulfilled, isFalse);

      final receivedFull = makeNeed(target: 200, received: 200, accepted: 0);
      expect(receivedFull.committedQuantity, 200);
      expect(receivedFull.remainingForApproval, 0);
      expect(receivedFull.remaining, 0);
      expect(receivedFull.isQuotaFull, isTrue);
      expect(receivedFull.isTargetFulfilled, isTrue);
    });

    test('clamps remaining and remainingForApproval to 0 when over target', () {
      final over = makeNeed(target: 200, received: 210, accepted: 30);

      expect(over.committedQuantity, 240);
      expect(over.remaining, 0);
      expect(over.remainingForApproval, 0);
      expect(over.isTargetFulfilled, isTrue);
      expect(over.isQuotaFull, isTrue);
    });

    test('withQuotas and withReceived preserve fields and update quotas', () {
      final base = makeNeed(target: 200, received: 20, accepted: 80);

      final updatedQuotas = base.withQuotas(received: 50, accepted: 100);
      expect(updatedQuotas.id, base.id);
      expect(updatedQuotas.campaignId, base.campaignId);
      expect(updatedQuotas.itemName, base.itemName);
      expect(updatedQuotas.targetQuantity, 200);
      expect(updatedQuotas.unit, base.unit);
      expect(updatedQuotas.receivedQuantity, 50);
      expect(updatedQuotas.acceptedQuantity, 100);
      expect(updatedQuotas.committedQuantity, 150);
      expect(updatedQuotas.remainingForApproval, 50);

      final updatedReceived = updatedQuotas.withReceived(90);
      expect(updatedReceived.receivedQuantity, 90);
      expect(updatedReceived.acceptedQuantity, 100);
      expect(updatedReceived.committedQuantity, 190);
      expect(updatedReceived.remaining, 110);
      expect(updatedReceived.remainingForApproval, 10);
    });

    test('fromMap parses target_quantity and attaches received/accepted quotas', () {
      final need = GoodsNeed.fromMap(
        {
          'id': 'need-map',
          'campaign_id': 'camp-map',
          'item_name': 'Air Mineral',
          'target_quantity': '200',
          'unit': 'dus',
        },
        received: 40,
        accepted: 60,
      );

      expect(need.targetQuantity, 200);
      expect(need.committedQuantity, 100);
      expect(need.remainingForApproval, 100);
      expect(need.remaining, 160);
    });
  });

  group('Evaluation #15 — Goods offer approval quota enforcement', () {
    test('blocks second offer of 200 and even 1 when first 200 is accepted', () {
      final need = makeNeed(target: 200, accepted: 200);
      final secondOffer200 = makeOffer(id: 'offer-2', quantity: 200);
      final secondOffer1 = makeOffer(id: 'offer-3', quantity: 1);

      expect(
        GoodsPolicy.canApproveOffer(
          campaignStatus: CampaignStatus.active,
          deadline: futureDeadline,
          offer: secondOffer200,
          need: need,
          now: referenceNow,
        ),
        isFalse,
      );
      expect(
        GoodsPolicy.canApproveOffer(
          campaignStatus: CampaignStatus.active,
          deadline: futureDeadline,
          offer: secondOffer1,
          need: need,
          now: referenceNow,
        ),
        isFalse,
      );
    });

    test('allows exact remaining 80 and blocks 81 when 120 already accepted', () {
      final need = makeNeed(target: 200, accepted: 120);
      final offer80 = makeOffer(id: 'offer-80', quantity: 80);
      final offer81 = makeOffer(id: 'offer-81', quantity: 81);

      expect(
        GoodsPolicy.canApproveOffer(
          campaignStatus: CampaignStatus.active,
          deadline: futureDeadline,
          offer: offer80,
          need: need,
          now: referenceNow,
        ),
        isTrue,
      );
      expect(
        GoodsPolicy.canApproveOffer(
          campaignStatus: CampaignStatus.active,
          deadline: futureDeadline,
          offer: offer81,
          need: need,
          now: referenceNow,
        ),
        isFalse,
      );
    });

    test('counts both received and accepted toward approval quota', () {
      final need = makeNeed(target: 200, received: 50, accepted: 70);

      expect(
        GoodsPolicy.canApproveOffer(
          campaignStatus: CampaignStatus.active,
          deadline: futureDeadline,
          offer: makeOffer(quantity: 80),
          need: need,
          now: referenceNow,
        ),
        isTrue,
      );
      expect(
        GoodsPolicy.canApproveOffer(
          campaignStatus: CampaignStatus.active,
          deadline: futureDeadline,
          offer: makeOffer(quantity: 81),
          need: need,
          now: referenceNow,
        ),
        isFalse,
      );
    });
  });

  group('GoodsPolicy.canApproveOffer (P0-1 & P0-2 / #15, #16)', () {
    test('returns true for active campaign, future deadline, offered, within quota', () {
      expect(
        GoodsPolicy.canApproveOffer(
          campaignStatus: CampaignStatus.active,
          deadline: futureDeadline,
          offer: makeOffer(quantity: 50),
          need: makeNeed(target: 200, received: 100),
          now: referenceNow,
        ),
        isTrue,
      );
    });

    test('returns false for all non-active campaign statuses', () {
      const blockedStatuses = [
        CampaignStatus.completed,
        CampaignStatus.reported,
        CampaignStatus.pendingReview,
        CampaignStatus.rejected,
        CampaignStatus.draft,
        CampaignStatus.disbursed,
      ];

      for (final status in blockedStatuses) {
        expect(
          GoodsPolicy.canApproveOffer(
            campaignStatus: status,
            deadline: futureDeadline,
            offer: makeOffer(quantity: 10),
            need: makeNeed(target: 200),
            now: referenceNow,
          ),
          isFalse,
          reason: 'status=$status must block offer approval',
        );
      }
    });

    test('returns false when deadline is in the past or equal to now', () {
      expect(
        GoodsPolicy.canApproveOffer(
          campaignStatus: CampaignStatus.active,
          deadline: pastDeadline,
          offer: makeOffer(quantity: 10),
          need: makeNeed(target: 200),
          now: referenceNow,
        ),
        isFalse,
      );
      expect(
        GoodsPolicy.canApproveOffer(
          campaignStatus: CampaignStatus.active,
          deadline: referenceNow,
          offer: makeOffer(quantity: 10),
          need: makeNeed(target: 200),
          now: referenceNow,
        ),
        isFalse,
      );
    });

    test('returns false when offer status is not offered', () {
      const nonOfferedStatuses = [
        GoodsOfferStatus.accepted,
        GoodsOfferStatus.rejected,
        GoodsOfferStatus.received,
        GoodsOfferStatus.cancelled,
      ];

      for (final offerStatus in nonOfferedStatuses) {
        expect(
          GoodsPolicy.canApproveOffer(
            campaignStatus: CampaignStatus.active,
            deadline: futureDeadline,
            offer: makeOffer(quantity: 10, status: offerStatus),
            need: makeNeed(target: 200),
            now: referenceNow,
          ),
          isFalse,
          reason: 'offerStatus=$offerStatus must block offer approval',
        );
      }
    });
  });

  group('GoodsPolicy.canRejectOffer (P0-2 / #16)', () {
    test('returns true on active and completed for offered status', () {
      for (final status in [CampaignStatus.active, CampaignStatus.completed]) {
        expect(
          GoodsPolicy.canRejectOffer(
            campaignStatus: status,
            offer: makeOffer(status: GoodsOfferStatus.offered),
          ),
          isTrue,
          reason: 'status=$status should allow rejecting offered items',
        );
      }
    });

    test('returns false on reported, draft, pending_review, rejected', () {
      const blockedStatuses = [
        CampaignStatus.reported,
        CampaignStatus.draft,
        CampaignStatus.pendingReview,
        CampaignStatus.rejected,
        CampaignStatus.disbursed,
      ];

      for (final status in blockedStatuses) {
        expect(
          GoodsPolicy.canRejectOffer(
            campaignStatus: status,
            offer: makeOffer(status: GoodsOfferStatus.offered),
          ),
          isFalse,
          reason: 'status=$status must block rejecting offers',
        );
      }
    });

    test('returns false when offer is already accepted, received, rejected, or cancelled', () {
      const nonOfferedStatuses = [
        GoodsOfferStatus.accepted,
        GoodsOfferStatus.received,
        GoodsOfferStatus.rejected,
        GoodsOfferStatus.cancelled,
      ];

      for (final offerStatus in nonOfferedStatuses) {
        expect(
          GoodsPolicy.canRejectOffer(
            campaignStatus: CampaignStatus.active,
            offer: makeOffer(status: offerStatus),
          ),
          isFalse,
          reason: 'offerStatus=$offerStatus must not be rejectable',
        );
      }
    });
  });

  group('GoodsPolicy.canScheduleHandover (P0-2 / #16)', () {
    test('returns true on active and completed for accepted offers', () {
      for (final status in [CampaignStatus.active, CampaignStatus.completed]) {
        expect(
          GoodsPolicy.canScheduleHandover(
            campaignStatus: status,
            offer: makeOffer(status: GoodsOfferStatus.accepted),
          ),
          isTrue,
          reason: 'status=$status should allow scheduling handover',
        );
      }
    });

    test('returns false on reported or other non-active/completed statuses', () {
      const blockedStatuses = [
        CampaignStatus.reported,
        CampaignStatus.draft,
        CampaignStatus.pendingReview,
        CampaignStatus.rejected,
        CampaignStatus.disbursed,
      ];

      for (final status in blockedStatuses) {
        expect(
          GoodsPolicy.canScheduleHandover(
            campaignStatus: status,
            offer: makeOffer(status: GoodsOfferStatus.accepted),
          ),
          isFalse,
          reason: 'status=$status must block scheduling handover',
        );
      }
    });

    test('returns false for offered, received, rejected, and cancelled offers', () {
      const nonAcceptedStatuses = [
        GoodsOfferStatus.offered,
        GoodsOfferStatus.received,
        GoodsOfferStatus.rejected,
        GoodsOfferStatus.cancelled,
      ];

      for (final offerStatus in nonAcceptedStatuses) {
        expect(
          GoodsPolicy.canScheduleHandover(
            campaignStatus: CampaignStatus.active,
            offer: makeOffer(status: offerStatus),
          ),
          isFalse,
          reason: 'offerStatus=$offerStatus must block scheduling handover',
        );
      }
    });
  });

  group('GoodsPolicy.canConfirmReceipt (P0-1 & P0-2 / #15, #16)', () {
    test('returns true on active and completed with handover and quantity within remaining', () {
      final need = makeNeed(target: 200, received: 120, accepted: 80);
      final offer = makeOffer(
        quantity: 80,
        status: GoodsOfferStatus.accepted,
        handover: sampleHandover,
      );

      for (final status in [CampaignStatus.active, CampaignStatus.completed]) {
        expect(
          GoodsPolicy.canConfirmReceipt(
            campaignStatus: status,
            offer: offer,
            need: need,
          ),
          isTrue,
          reason: 'status=$status should allow confirming scheduled receipt',
        );
      }
    });

    test('returns false when handover is null', () {
      final need = makeNeed(target: 200, received: 0, accepted: 50);
      final unscheduledOffer = makeOffer(
        quantity: 50,
        status: GoodsOfferStatus.accepted,
        handover: null,
      );

      expect(
        GoodsPolicy.canConfirmReceipt(
          campaignStatus: CampaignStatus.active,
          offer: unscheduledOffer,
          need: need,
        ),
        isFalse,
      );
    });

    test('returns false when campaign is reported, pending_review, rejected, or draft', () {
      final need = makeNeed(target: 200, received: 0, accepted: 50);
      final offer = makeOffer(
        quantity: 50,
        status: GoodsOfferStatus.accepted,
        handover: sampleHandover,
      );

      const blockedStatuses = [
        CampaignStatus.reported,
        CampaignStatus.pendingReview,
        CampaignStatus.rejected,
        CampaignStatus.draft,
        CampaignStatus.disbursed,
      ];

      for (final status in blockedStatuses) {
        expect(
          GoodsPolicy.canConfirmReceipt(
            campaignStatus: status,
            offer: offer,
            need: need,
          ),
          isFalse,
          reason: 'status=$status must block receipt confirmation',
        );
      }
    });

    test('returns false when offer status is not accepted', () {
      final need = makeNeed(target: 200);
      const nonAcceptedStatuses = [
        GoodsOfferStatus.offered,
        GoodsOfferStatus.received,
        GoodsOfferStatus.rejected,
        GoodsOfferStatus.cancelled,
      ];

      for (final offerStatus in nonAcceptedStatuses) {
        expect(
          GoodsPolicy.canConfirmReceipt(
            campaignStatus: CampaignStatus.active,
            offer: makeOffer(
              quantity: 10,
              status: offerStatus,
              handover: sampleHandover,
            ),
            need: need,
          ),
          isFalse,
          reason: 'offerStatus=$offerStatus must block receipt confirmation',
        );
      }
    });

    test('over-receipt guard blocks confirming quantity exceeding need.remaining', () {
      final need = makeNeed(target: 200, received: 150, accepted: 50);

      expect(
        GoodsPolicy.canConfirmReceipt(
          campaignStatus: CampaignStatus.active,
          offer: makeOffer(
            quantity: 50,
            status: GoodsOfferStatus.accepted,
            handover: sampleHandover,
          ),
          need: need,
        ),
        isTrue,
      );
      expect(
        GoodsPolicy.canConfirmReceipt(
          campaignStatus: CampaignStatus.active,
          offer: makeOffer(
            quantity: 51,
            status: GoodsOfferStatus.accepted,
            handover: sampleHandover,
          ),
          need: need,
        ),
        isFalse,
      );

      final fulfilledNeed = makeNeed(target: 200, received: 200);
      expect(
        GoodsPolicy.canConfirmReceipt(
          campaignStatus: CampaignStatus.completed,
          offer: makeOffer(
            quantity: 1,
            status: GoodsOfferStatus.accepted,
            handover: sampleHandover,
          ),
          need: fulfilledNeed,
        ),
        isFalse,
      );
    });
  });
}
