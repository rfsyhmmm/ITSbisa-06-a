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
}
