import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/widgets/campaign_card.dart';

void main() {
  const campaign1 = Campaign(
    id: 'c1',
    title: 'Penggalangan Dana Uang Duka Mahasiswa ITS 2026',
    organizer: 'ITS 2026',
    category: 'Sosial',
    targetAmount: 1000000,
    collectedAmount: 200000,
    daysLeft: 7,
    isVerified: true,
  );

  const campaign2 = Campaign(
    id: 'c2',
    title: 'Pak Bimbang butuh dana Balanced Scorecard',
    organizer: 'Pak Bimbang',
    category: 'Sosial',
    targetAmount: 1000000,
    collectedAmount: 1000,
    daysLeft: 1,
    isVerified: false,
  );

  testWidgets(
    'Horizontal CampaignCards have equal height and unclipped Donate button',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CampaignCard(
                      campaign: campaign1,
                      width: 190,
                      fillHeight: true,
                      onDonate: () {},
                    ),
                    const SizedBox(width: 8),
                    CampaignCard(
                      campaign: campaign2,
                      width: 190,
                      fillHeight: true,
                      onDonate: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final cards = find.byType(Card);
      final buttons = find.byType(FilledButton);
      expect(cards, findsNWidgets(2));
      expect(buttons, findsNWidgets(2));

      final rect1 = tester.getRect(cards.at(0));
      final rect2 = tester.getRect(cards.at(1));
      final btnRect1 = tester.getRect(buttons.at(0));
      final btnRect2 = tester.getRect(buttons.at(1));

      expect(rect1.height, equals(rect2.height));
      expect(rect1.contains(btnRect1.topLeft), isTrue);
      expect(rect1.contains(btnRect1.bottomRight), isTrue);
      expect(rect2.contains(btnRect2.topLeft), isTrue);
      expect(rect2.contains(btnRect2.bottomRight), isTrue);
      expect(btnRect1.bottom, equals(btnRect2.bottom));

      expect(find.text('Donasi'), findsNWidgets(2));
      expect(find.text('Sisa hari'), findsNWidgets(2));
      expect(find.text('Rp200.000'), findsOneWidget);
      expect(find.text('Rp1.000'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    },
  );

  testWidgets('Two-column grid CampaignCards stretch evenly without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: CampaignCard(
                      campaign: campaign1,
                      fillHeight: true,
                      onDonate: () {},
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CampaignCard(
                      campaign: campaign2,
                      fillHeight: true,
                      onDonate: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final cards = find.byType(Card);
    expect(cards, findsNWidgets(2));
    expect(
      tester.getSize(cards.at(0)).height,
      equals(tester.getSize(cards.at(1)).height),
    );
  });

  testWidgets('Standalone CampaignCard works in unbounded ListView', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              CampaignCard(campaign: campaign1, onDonate: () {}),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Donate'), findsOneWidget);
  });
}
