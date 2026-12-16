import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/widgets/image_preview_dialog.dart';

final _samplePng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

void main() {
  final now = DateTime(2026, 12, 16, 13, 0);
  final future = now.add(const Duration(days: 5));
  final past = now.subtract(const Duration(minutes: 1));

  GoodsOffer offer({
    String id = 'o1',
    String? needId = 'n1',
    String itemName = 'Kok',
    int quantity = 10,
    String status = GoodsOfferStatus.offered,
  }) => GoodsOffer(
    id: id,
    campaignId: 'c1',
    needId: needId,
    itemName: itemName,
    quantity: quantity,
    unit: 'buah',
    status: status,
  );

  group('Partial goods approval policy', () {
    test(
      'offer of 10 on remaining quota 7 allows partial approval up to 7',
      () {
        const need = GoodsNeed(
          id: 'n1',
          itemName: 'Kok',
          targetQuantity: 10,
          unit: 'buah',
          receivedQuantity: 3,
          acceptedQuantity: 0,
        );
        final o = offer(quantity: 10);

        expect(
          GoodsPolicy.canApproveOffer(
            campaignStatus: 'active',
            deadline: future,
            offer: o,
            need: need,
            now: now,
          ),
          isFalse,
        );
        expect(
          GoodsPolicy.maxApprovableQuantity(
            campaignStatus: 'active',
            deadline: future,
            offer: o,
            need: need,
            now: now,
          ),
          7,
        );
        expect(
          GoodsPolicy.canApproveOfferWithQuantity(
            campaignStatus: 'active',
            deadline: future,
            offer: o,
            approvedQuantity: 7,
            need: need,
            now: now,
          ),
          isTrue,
        );
        expect(
          GoodsPolicy.canApproveOfferWithQuantity(
            campaignStatus: 'active',
            deadline: future,
            offer: o,
            approvedQuantity: 1,
            need: need,
            now: now,
          ),
          isTrue,
        );
        expect(
          GoodsPolicy.canApproveOfferWithQuantity(
            campaignStatus: 'active',
            deadline: future,
            offer: o,
            approvedQuantity: 8,
            need: need,
            now: now,
          ),
          isFalse,
        );
        expect(
          GoodsPolicy.canApproveOfferWithQuantity(
            campaignStatus: 'active',
            deadline: future,
            offer: o,
            approvedQuantity: 0,
            need: need,
            now: now,
          ),
          isFalse,
        );
      },
    );

    test('blocks partial approval when quota is 0, completed, or expired', () {
      const fullNeed = GoodsNeed(
        id: 'n1',
        itemName: 'Kok',
        targetQuantity: 10,
        unit: 'buah',
        receivedQuantity: 6,
        acceptedQuantity: 4,
      );
      const openNeed = GoodsNeed(
        id: 'n1',
        itemName: 'Kok',
        targetQuantity: 10,
        unit: 'buah',
        receivedQuantity: 3,
      );
      final o = offer(quantity: 10);

      expect(
        GoodsPolicy.maxApprovableQuantity(
          campaignStatus: 'active',
          deadline: future,
          offer: o,
          need: fullNeed,
          now: now,
        ),
        0,
      );
      expect(
        GoodsPolicy.maxApprovableQuantity(
          campaignStatus: 'completed',
          deadline: future,
          offer: o,
          need: openNeed,
          now: now,
        ),
        0,
      );
      expect(
        GoodsPolicy.maxApprovableQuantity(
          campaignStatus: 'active',
          deadline: past,
          offer: o,
          need: openNeed,
          now: now,
        ),
        0,
      );
    });
  });

  group('Goods item filter helper', () {
    test('filters offers by needId and legacy itemName fallback', () {
      final list = [
        offer(id: 'o1', needId: 'n1', itemName: 'Kok'),
        offer(id: 'o2', needId: 'n2', itemName: 'Raket'),
        offer(id: 'o3', needId: null, itemName: ' kok '),
      ];

      expect(filterGoodsOffers(list).length, 3);
      expect(
        filterGoodsOffers(
          list,
          needId: 'n1',
          needItemName: 'Kok',
        ).map((e) => e.id),
        ['o1', 'o3'],
      );
      expect(
        filterGoodsOffers(
          list,
          needId: 'n2',
          needItemName: 'Raket',
        ).map((e) => e.id),
        ['o2'],
      );
    });
  });

  group('Uncropped image preview dialog', () {
    testWidgets('tapping thumbnail opens full uncropped InteractiveViewer', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TappableImagePreview(
                onTap: () => ImagePreviewDialog.showMemory(
                  context,
                  _samplePng,
                  title: 'Bukti serah terima barang',
                ),
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Image.memory(_samplePng, fit: BoxFit.cover),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(TappableImagePreview));
      await tester.pumpAndSettle();

      expect(find.byType(ImagePreviewDialog), findsOneWidget);
      expect(find.text('Bukti serah terima barang'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);

      final dialogImage = tester.widget<Image>(
        find.descendant(
          of: find.byType(ImagePreviewDialog),
          matching: find.byType(Image),
        ),
      );
      expect(dialogImage.fit, BoxFit.contain);

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      expect(find.byType(ImagePreviewDialog), findsNothing);
    });
  });
}
