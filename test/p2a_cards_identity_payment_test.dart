import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/donation.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/campaign/donation_form_page.dart';
import 'package:itsbisa/screens/campaign/donation_success_page.dart';
import 'package:itsbisa/screens/campaign/payment_status_page.dart';
import 'package:itsbisa/screens/home/home_page.dart';
import 'package:itsbisa/screens/splash/splash_page.dart';
import 'package:itsbisa/services/donation_service.dart';
import 'package:itsbisa/widgets/campaign_card.dart';
import 'package:itsbisa/widgets/campaign_cover.dart';
import 'package:itsbisa/widgets/campaign_explore_lists.dart';

void main() {
  Campaign moneyCampaign({
    String id = 'money-1',
    String title = 'Bantuan UKT',
    String organizer = 'BEM ITS',
    String category = 'UKT',
    int targetAmount = 10000000,
    int collectedAmount = 4500000,
    int daysLeft = 14,
    bool isVerified = true,
    String status = CampaignStatus.active,
    String? coverImageUrl,
    DateTime? deadline,
  }) => Campaign(
    id: id,
    title: title,
    organizer: organizer,
    category: category,
    targetAmount: targetAmount,
    collectedAmount: collectedAmount,
    daysLeft: daysLeft,
    isVerified: isVerified,
    status: status,
    coverImageUrl: coverImageUrl,
    deadline: deadline ?? DateTime.now().add(const Duration(days: 14)),
    story: 'Bantuan biaya pendidikan mahasiswa ITS yang membutuhkan.',
    campaignType: 'money',
  );

  Campaign goodsCampaign({
    String id = 'goods-1',
    String title = 'Kampanye Kursi untuk 4201 dan 4202 Teknik Informatika',
    String organizer = 'Himpunan Mahasiswa Teknik Informatika ITS',
    String category = 'Sarana Belajar',
    int daysLeft = 10,
    bool isVerified = true,
    String status = CampaignStatus.active,
    String? coverImageUrl = '',
    DateTime? deadline,
  }) => Campaign(
    id: id,
    title: title,
    organizer: organizer,
    category: category,
    targetAmount: 0,
    collectedAmount: 0,
    daysLeft: daysLeft,
    isVerified: isVerified,
    status: status,
    coverImageUrl: coverImageUrl,
    deadline: deadline ?? DateTime.now().add(const Duration(days: 10)),
    story: 'Pengadaan kursi belajar untuk ruang kelas 4201 dan 4202.',
    campaignType: 'goods',
  );

  GoodsNeed sampleGoodsNeed({
    String id = 'need-1',
    String campaignId = 'goods-1',
    String itemName = 'Kursi Kuliah Lipat',
    int targetQuantity = 40,
    int receivedQuantity = 15,
    String unit = 'Unit',
  }) => GoodsNeed(
    id: id,
    campaignId: campaignId,
    itemName: itemName,
    targetQuantity: targetQuantity,
    receivedQuantity: receivedQuantity,
    unit: unit,
  );

  Future<void> setMobileViewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget wrapWithMediaQuery({
    required Widget child,
    double textScale = 1.0,
  }) {
    return MaterialApp(
      builder: (context, appChild) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: appChild!,
      ),
      home: Scaffold(body: child),
    );
  }

  group('#27 & #28 Dynamic Cards & Zero Overflow', () {
    for (final scale in [1.0, 1.25]) {
      testWidgets(
        'Mixed horizontal carousel aligns card heights with zero overflow at ${scale}x text scale',
        (tester) async {
          await setMobileViewport(tester);

          const moneyKey = Key('money-card');
          const goodsKey = Key('goods-card');
          const reportedKey = Key('reported-goods-card');

          final money = moneyCampaign(
            id: 'm1',
            title: 'Bantuan UKT',
            coverImageUrl: null,
          );
          final goods = goodsCampaign(
            id: 'g1',
            title: 'Kampanye Kursi untuk 4201 dan 4202 Teknik Informatika',
            coverImageUrl: '',
          );
          final reportedGoods = goodsCampaign(
            id: 'g2',
            title: 'Bantuan Buku Referensi Lab',
            coverImageUrl: null,
            status: CampaignStatus.reported,
          );
          final need = sampleGoodsNeed(campaignId: goods.id);

          await tester.pumpWidget(
            wrapWithMediaQuery(
              textScale: scale,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CampaignCard(
                        key: moneyKey,
                        campaign: money,
                        width: 204,
                        fillHeight: true,
                        onDonate: () {},
                      ),
                      const SizedBox(width: 10),
                      CampaignCard(
                        key: goodsKey,
                        campaign: goods,
                        width: 204,
                        fillHeight: true,
                        goodsSummary: need,
                        onDonate: () {},
                      ),
                      const SizedBox(width: 10),
                      CampaignCard(
                        key: reportedKey,
                        campaign: reportedGoods,
                        width: 204,
                        fillHeight: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);

          final moneyRect = tester.getRect(find.byKey(moneyKey));
          final goodsRect = tester.getRect(find.byKey(goodsKey));
          final reportedRect = tester.getRect(find.byKey(reportedKey));

          expect(moneyRect.height, greaterThan(0));
          expect(moneyRect.height, equals(goodsRect.height));
          expect(goodsRect.height, equals(reportedRect.height));

          for (final key in [moneyKey, goodsKey, reportedKey]) {
            final cardFinder = find.byKey(key);
            final card = tester.widget<Card>(
              find.descendant(of: cardFinder, matching: find.byType(Card)),
            );
            expect(card.margin, EdgeInsets.zero);

            final cardInkWell = find
                .descendant(of: cardFinder, matching: find.byType(InkWell))
                .first;
            final bodyPadding = tester.widget<Padding>(
              find
                  .descendant(of: cardInkWell, matching: find.byType(Padding))
                  .first,
            );
            expect(bodyPadding.padding, const EdgeInsets.all(12));
          }
        },
      );
    }

    for (final scale in [1.0, 1.25]) {
      testWidgets(
        'HorizontalMoneyCampaignList gives sibling cards equal height with zero overflow at ${scale}x',
        (tester) async {
          await setMobileViewport(tester);

          final campaigns = [
            moneyCampaign(
              id: 'm-short',
              title: 'Bantuan UKT',
              coverImageUrl: null,
            ),
            moneyCampaign(
              id: 'm-long',
              title:
                  'Bantuan Biaya Kuliah dan Kebutuhan Hidup Mahasiswa Terdampak',
              coverImageUrl: null,
            ),
          ];

          await tester.pumpWidget(
            wrapWithMediaQuery(
              textScale: scale,
              child: HorizontalMoneyCampaignList(
                campaigns: campaigns,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onOpen: (c, {donate = false}) {},
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);

          final cards = find.byType(CampaignCard);
          expect(cards, findsNWidgets(2));

          final firstRect = tester.getRect(cards.at(0));
          final secondRect = tester.getRect(cards.at(1));
          expect(firstRect.height, greaterThan(0));
          expect(firstRect.height, equals(secondRect.height));

          for (var i = 0; i < campaigns.length; i++) {
            final card = cards.at(i);
            final campaign = campaigns[i];
            Finder inCard(Finder matching) =>
                find.descendant(of: card, matching: matching);

            expect(tester.widget<CampaignCard>(card).fillHeight, isTrue);
            final cardRect = tester.getRect(card);
            final coverRect = tester.getRect(
              inCard(find.byType(CampaignCover)),
            );
            final organizerRect = tester.getRect(
              inCard(find.text(campaign.organizer)),
            );
            final titleRect = tester.getRect(inCard(find.text(campaign.title)));
            final progressRect = tester.getRect(
              inCard(find.byType(LinearProgressIndicator)),
            );
            final buttonRect = tester.getRect(
              inCard(find.byType(FilledButton)),
            );

            expect(coverRect.topLeft, cardRect.topLeft);
            expect(coverRect.right, cardRect.right);
            expect(coverRect.bottom, lessThan(organizerRect.top));
            expect(organizerRect.bottom, lessThan(titleRect.top));
            expect(titleRect.bottom, lessThan(progressRect.top));
            expect(progressRect.bottom, lessThan(buttonRect.top));
          }
        },
      );
    }

    testWidgets(
      'VerticalGoodsCampaignList uses fillHeight: false and renders snugly with zero overflow',
      (tester) async {
        await setMobileViewport(tester);

        final activeLong = goodsCampaign(
          id: 'g-active',
          title: 'Kampanye Kursi untuk 4201 dan 4202 Teknik Informatika',
          coverImageUrl: '',
          status: CampaignStatus.active,
        );
        final completedShort = goodsCampaign(
          id: 'g-completed',
          title: 'Buku Paket',
          coverImageUrl: null,
          status: CampaignStatus.completed,
        );
        final needs = {
          activeLong.id: sampleGoodsNeed(campaignId: activeLong.id),
        };

        await tester.pumpWidget(
          wrapWithMediaQuery(
            textScale: 1.25,
            child: SingleChildScrollView(
              child: VerticalGoodsCampaignList(
                campaigns: [activeLong, completedShort],
                goodsNeeds: needs,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onOpen: (c, {donate = false}) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        final cards = find.byType(CampaignCard);
        expect(cards, findsNWidgets(2));

        for (var i = 0; i < 2; i++) {
          final cardWidget = tester.widget<CampaignCard>(cards.at(i));
          expect(cardWidget.fillHeight, isFalse);
        }

        // No Spacer should be inserted when fillHeight is false.
        expect(
          find.descendant(
            of: find.byType(VerticalGoodsCampaignList),
            matching: find.byType(Spacer),
          ),
          findsNothing,
        );

        final activeRect = tester.getRect(cards.at(0));
        final completedRect = tester.getRect(cards.at(1));
        expect(completedRect.height, greaterThan(0));
        expect(completedRect.height, lessThan(activeRect.height));
      },
    );
  });

  group('#19 Real Account Name Resolution', () {
    group('resolveGreetingName', () {
      test('prefers trimmed profileFullName over metadata and email', () {
        expect(
          resolveGreetingName(
            profileFullName: '  Budi Santoso  ',
            metadataFullName: 'Budi Metadata',
            email: 'budi.santoso@student.its.ac.id',
          ),
          'Budi Santoso',
        );
      });

      test('falls back to metadataFullName when profileFullName is blank/null', () {
        expect(
          resolveGreetingName(
            profileFullName: null,
            metadataFullName: '  Siti Rahma  ',
            email: 'siti@its.ac.id',
          ),
          'Siti Rahma',
        );
        expect(
          resolveGreetingName(
            profileFullName: '   ',
            metadataFullName: 'Siti Rahma',
            email: 'siti@its.ac.id',
          ),
          'Siti Rahma',
        );
      });

      test('falls back to email local-part when both names are blank/null', () {
        expect(
          resolveGreetingName(
            profileFullName: '',
            metadataFullName: '  ',
            email: '  andi.wijaya@student.its.ac.id  ',
          ),
          'andi.wijaya',
        );
        expect(
          resolveGreetingName(email: 'dosen.its@its.ac.id'),
          'dosen.its',
        );
      });

      test('falls back to Pengguna ITS when everything is blank/null', () {
        expect(resolveGreetingName(), 'Pengguna ITS');
        expect(
          resolveGreetingName(
            profileFullName: '   ',
            metadataFullName: '',
            email: '   ',
          ),
          'Pengguna ITS',
        );
        expect(
          resolveGreetingName(email: '@its.ac.id'),
          'Pengguna ITS',
        );
      });
    });

    group('DonationService.resolveDonorDisplayName', () {
      test('prefers trimmed profileFullName over metadata and email', () {
        expect(
          DonationService.resolveDonorDisplayName(
            profileFullName: '  Nadia Putri  ',
            metadataFullName: 'Nadia Meta',
            email: 'nadia@its.ac.id',
          ),
          'Nadia Putri',
        );
      });

      test('falls back to metadataFullName when profileFullName is blank/null', () {
        expect(
          DonationService.resolveDonorDisplayName(
            profileFullName: null,
            metadataFullName: '  Dimas Pratama  ',
            email: 'dimas@its.ac.id',
          ),
          'Dimas Pratama',
        );
        expect(
          DonationService.resolveDonorDisplayName(
            profileFullName: '   ',
            metadataFullName: 'Dimas Pratama',
            email: 'dimas@its.ac.id',
          ),
          'Dimas Pratama',
        );
      });

      test('falls back to email local-part when both names are blank/null', () {
        expect(
          DonationService.resolveDonorDisplayName(
            profileFullName: '',
            metadataFullName: ' ',
            email: '  raka.pratama@student.its.ac.id  ',
          ),
          'raka.pratama',
        );
      });

      test('falls back to default or custom fallback when values are blank/invalid', () {
        expect(DonationService.resolveDonorDisplayName(), 'Pengguna ITS');
        expect(
          DonationService.resolveDonorDisplayName(
            profileFullName: ' ',
            metadataFullName: '',
            email: '@its.ac.id',
          ),
          'Pengguna ITS',
        );
        expect(
          DonationService.resolveDonorDisplayName(
            profileFullName: '',
            metadataFullName: null,
            email: 'not-an-email',
            fallback: 'Nama akun saya',
          ),
          'Nama akun saya',
        );
      });

      test('sync and async helpers return fallback safely without Supabase init', () async {
        expect(
          DonationService.currentUserDisplayNameSync(
            fallback: 'Nama akun saya',
          ),
          'Nama akun saya',
        );
        expect(
          await DonationService.fetchMyDisplayName(fallback: 'Nama akun saya'),
          'Nama akun saya',
        );
      });
    });

    testWidgets(
      'DonationFormPage renders without Supabase init and shows account name & Anonim options',
      (tester) async {
        final campaign = moneyCampaign(
          id: 'donate-1',
          title: 'Bantuan UKT Semester Genap',
          coverImageUrl: null,
        );

        await tester.pumpWidget(
          MaterialApp(home: DonationFormPage(campaign: campaign)),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Donasi Dana'), findsOneWidget);
        expect(find.text('Tampilkan nama'), findsOneWidget);

        await tester.drag(find.byType(ListView), const Offset(0, -250));
        await tester.pumpAndSettle();

        final dropdownFinder = find.byType(DropdownButtonFormField<bool>);
        expect(dropdownFinder, findsOneWidget);
        expect(find.text('Nama akun saya'), findsOneWidget);

        await tester.tap(dropdownFinder);
        await tester.pumpAndSettle();

        expect(find.text('Anonim'), findsWidgets);
        await tester.tap(find.text('Anonim').last);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Anonim'), findsOneWidget);
      },
    );
  });

  group('#22 Midtrans Finish URL Resolution', () {
    test('returns mobile deep link when isWeb is false', () {
      expect(
        DonationService.resolveFinishUrl(isWeb: false),
        'itsbisa://payment-finish',
      );
      expect(
        DonationService.resolveFinishUrl(
          isWeb: false,
          baseUri: Uri.parse('https://itsbisa.pages.dev/campaign/123'),
        ),
        'itsbisa://payment-finish',
      );
    });

    test('returns origin with trailing slash for http localhost web URI', () {
      expect(
        DonationService.resolveFinishUrl(
          isWeb: true,
          baseUri: Uri.parse('http://localhost:4754/#/donasi'),
        ),
        'http://localhost:4754/',
      );
    });

    test('returns origin with trailing slash for https web URI', () {
      expect(
        DonationService.resolveFinishUrl(
          isWeb: true,
          baseUri: Uri.parse('https://itsbisa.pages.dev/campaign/123'),
        ),
        'https://itsbisa.pages.dev/',
      );
    });

    test('falls back to mobile deep link for non-http(s) web URI', () {
      expect(
        DonationService.resolveFinishUrl(
          isWeb: true,
          baseUri: Uri.parse('file:///index.html'),
        ),
        'itsbisa://payment-finish',
      );
    });

    test('extractPaymentReturnOrderId reads order_id from query or fragment', () {
      expect(
        DonationService.extractPaymentReturnOrderId(
          Uri.parse(
            'http://localhost:38272/?order_id=ITSB-8812&status_code=200&transaction_status=settlement',
          ),
        ),
        'ITSB-8812',
      );
      expect(
        DonationService.extractPaymentReturnOrderId(
          Uri.parse('http://localhost:38272/#/?order_id=ITSB-9911'),
        ),
        'ITSB-9911',
      );
      expect(
        DonationService.extractPaymentReturnOrderId(
          Uri.parse('http://localhost:38272/'),
        ),
        isNull,
      );
    });

    testWidgets(
      'SplashPage redirects paid Midtrans return directly to DonationSuccessPage with Home as root',
      (tester) async {
        SplashPage.resetHandledOrderId();
        final paidDonation = const Donation(
          id: 'don-1',
          campaignId: 'camp-1',
          campaignTitle: 'Bantuan UKT Semester Genap',
          amount: 50000,
          status: 'paid',
          orderId: 'ITSB-PAID-1',
          redirectUrl: 'https://app.sandbox.midtrans.com/snap/v4/redirection/x',
        );

        await tester.pumpWidget(
          MaterialApp(
            routes: {
              AppRoutes.authGate: (_) =>
                  const Scaffold(body: Center(child: Text('HOME_ROOT'))),
            },
            onGenerateRoute: (settings) {
              if (settings.name == AppRoutes.donationSuccess) {
                return MaterialPageRoute(
                  settings: settings,
                  builder: (_) =>
                      DonationSuccessPage(args: settings.arguments as PaymentArgs),
                );
              }
              return null;
            },
            home: SplashPage(
              initialUri: Uri.parse(
                'http://localhost:38272/?order_id=ITSB-PAID-1&status_code=200&transaction_status=settlement',
              ),
              resolveOrder: (orderId) async =>
                  orderId == 'ITSB-PAID-1' ? paidDonation : null,
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('Terima kasih atas kebaikanmu'), findsOneWidget);
        expect(find.text('Mulai donasi'), findsNothing);

        await tester.tap(find.text('Kembali ke beranda'));
        await tester.pumpAndSettle();

        expect(find.text('HOME_ROOT'), findsOneWidget);
      },
    );

    testWidgets(
      'SplashPage shows normal landing page when no order_id is present',
      (tester) async {
        SplashPage.resetHandledOrderId();
        await tester.pumpWidget(
          MaterialApp(
            home: SplashPage(initialUri: Uri.parse('http://localhost:38272/')),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Mulai donasi'), findsOneWidget);
      },
    );
  });
}
