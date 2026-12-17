import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:itsbisa/models/notification_item.dart';
import 'package:itsbisa/screens/notifikasi/notifications_page.dart';

void main() {
  List<NotificationItem> sample() => [
        NotificationItem(
          id: 'n1',
          type: 'donation_received',
          title: 'Donasi masuk',
          message: 'Kampanye "Bantu Banjir" menerima donasi baru.',
          createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
        NotificationItem(
          id: 'n2',
          type: 'goods_offer',
          title: 'Ada donasi barang baru',
          message: 'Seseorang menawarkan 5 pcs "Selimut".',
          isRead: true,
          createdAt: DateTime.now().subtract(const Duration(hours: 2)),
        ),
      ];

  test('kategori notifikasi sesuai type', () {
    final items = sample();
    expect(items[0].category, NotificationCategory.money);
    expect(items[1].category, NotificationCategory.goods);
    expect(
      NotificationItem.fromMap({
        'id': 'x',
        'type': 'badge_awarded',
        'title': 't',
        'message': 'm',
        'is_read': false,
      }).category,
      NotificationCategory.badge,
    );
  });

  testWidgets('menampilkan notifikasi dan menghapus satu notifikasi',
      (tester) async {
    final deleted = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsPage(
          onLoad: () async => sample(),
          onDelete: (id) async => deleted.add(id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Donasi masuk'), findsOneWidget);
    expect(find.text('Ada donasi barang baru'), findsOneWidget);
    expect(find.text('1 notifikasi belum dibaca'), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot')), findsOneWidget);

    await tester.tap(find.byTooltip('Hapus notifikasi').first);
    await tester.pumpAndSettle();

    expect(deleted, ['n1']);
    expect(find.text('Donasi masuk'), findsNothing);
    expect(find.text('Ada donasi barang baru'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('hapus semua notifikasi setelah konfirmasi', (tester) async {
    var deleteAllCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsPage(
          onLoad: () async => sample(),
          onDeleteAll: () async => deleteAllCalled = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Opsi notifikasi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus semua'));
    await tester.pumpAndSettle();

    expect(find.text('Hapus semua notifikasi?'), findsOneWidget);
    await tester.tap(find.text('Hapus Semua'));
    await tester.pumpAndSettle();

    expect(deleteAllCalled, isTrue);
    expect(find.text('Belum ada notifikasi'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('menampilkan keadaan kosong', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: NotificationsPage(onLoad: () async => const [])),
    );
    await tester.pumpAndSettle();
    expect(find.text('Belum ada notifikasi'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  group('target navigasi notifikasi', () {
    NotificationItem n(String type, [String? ref = 'ref-1']) => NotificationItem(
          id: type,
          type: type,
          title: type,
          message: '',
          referenceId: ref,
        );

    test('notifikasi barang membuka tawaran, dana membuka kampanye', () {
      expect(n('goods_offer').target?.kind,
          NotificationTargetKind.goodsOfferOwner);
      expect(n('goods_review').target?.kind,
          NotificationTargetKind.goodsOfferDetail);
      expect(n('donation_received').target?.kind,
          NotificationTargetKind.ownerCampaign);
      expect(n('payment_success').target?.kind,
          NotificationTargetKind.campaignDetail);
      expect(n('campaign_update').target?.referenceId, 'ref-1');
      expect(n('badge_awarded', null).target?.kind,
          NotificationTargetKind.badges);
    });

    test('tanpa reference atau type tak dikenal tidak membuka apa-apa', () {
      expect(n('donation_received', null).target, isNull);
      expect(n('jenis_lain').target, isNull);
    });
  });

  testWidgets('klik notifikasi membuka target dan menandai dibaca',
      (tester) async {
    final opened = <NotificationTarget>[];
    final marked = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsPage(
          onLoad: () async => [
            NotificationItem(
              id: 'n1',
              type: 'donation_received',
              title: 'Donasi masuk',
              message: 'Kampanye menerima donasi baru.',
              referenceId: 'camp-1',
              createdAt: DateTime.now(),
            ),
          ],
          onMarkRead: (id) async => marked.add(id),
          onOpenTarget: (target) async => opened.add(target),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lihat detail ›'), findsOneWidget);
    await tester.tap(find.text('Donasi masuk'));
    await tester.pumpAndSettle();

    expect(marked, ['n1']);
    expect(opened.single.kind, NotificationTargetKind.ownerCampaign);
    expect(opened.single.referenceId, 'camp-1');
    expect(find.byKey(const ValueKey('unread-dot')), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('filter Dana dan Barang', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: NotificationsPage(onLoad: () async => sample())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Semua (2)'), findsOneWidget);
    expect(find.text('Belum dibaca (1)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filter-goods')));
    await tester.pumpAndSettle();
    expect(find.text('Ada donasi barang baru'), findsOneWidget);
    expect(find.text('Donasi masuk'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-money')));
    await tester.pumpAndSettle();
    expect(find.text('Donasi masuk'), findsOneWidget);
    expect(find.text('Ada donasi barang baru'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-unread')));
    await tester.pumpAndSettle();
    expect(find.text('Donasi masuk'), findsOneWidget);
    expect(find.text('Ada donasi barang baru'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });
}
