import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/goods.dart';
import 'package:itsbisa/services/supabase_errors.dart';

/// Donasi barang sisi donatur (F15): kebutuhan, tawaran, dan riwayat tawaran.
///
/// SEMENTARA memakai data contoh di memori, karena tabel barang di database
/// (migration 005 dari Rafsyah) belum tersedia. Data contoh hilang saat
/// aplikasi ditutup. Setelah migration siap: isi cabang database di setiap
/// fungsi, lalu ubah [useDemoData] menjadi false.
class GoodsDonorService {
  GoodsDonorService._();

  static bool useDemoData = true;

  static const demoCampaignId = '00000000-0000-0000-0000-000000000b01';

  /// Kampanye barang contoh untuk menguji tampilan.
  static Campaign get demoCampaign => Campaign(
    id: demoCampaignId,
    title: 'Bantuan Barang untuk Posko Banjir (contoh)',
    organizer: 'Penggalang Contoh',
    category: 'Bencana Alam',
    targetAmount: 0,
    collectedAmount: 0,
    daysLeft: 14,
    isVerified: true,
    story:
    'Posko pengungsian membutuhkan beras, selimut, dan buku tulis untuk '
        'anak-anak. Barang bisa diantar langsung ke posko setelah tawaran '
        'Anda disetujui pemilik kampanye.',
    deadline: DateTime.now().add(const Duration(days: 14)),
    campaignType: 'goods',
  );

  static const List<GoodsNeed> _demoNeeds = [
    GoodsNeed(
      id: 'need-1',
      campaignId: demoCampaignId,
      itemName: 'Beras',
      unit: 'kg',
      targetQuantity: 100,
      receivedQuantity: 40,
    ),
    GoodsNeed(
      id: 'need-2',
      campaignId: demoCampaignId,
      itemName: 'Selimut',
      unit: 'lembar',
      targetQuantity: 50,
      receivedQuantity: 50,
    ),
    GoodsNeed(
      id: 'need-3',
      campaignId: demoCampaignId,
      itemName: 'Buku tulis',
      unit: 'buah',
      targetQuantity: 200,
      receivedQuantity: 20,
    ),
  ];

  static final List<GoodsOffer> _demoOffers = [];
  static int _seq = 0;

  static Never _notReady() =>
      throw const ItsbisaException(
        'Layanan donasi barang belum siap. Hubungi pengelola.',
      );

  /// Daftar kebutuhan barang suatu kampanye.
  static Future<List<GoodsNeed>> fetchNeeds(String campaignId) async {
    if (!useDemoData) _notReady();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return _demoNeeds;
  }

  /// Mengirim tawaran barang. Mengembalikan id tawaran.
  static Future<String> submitOffer({
    required String campaignId,
    required String needId,
    required int quantity,
    String? note,
  }) async {
    if (!useDemoData) _notReady();
    final need = _demoNeeds.where((n) => n.id == needId).firstOrNull;
    if (need == null) {
      throw const ItsbisaException('Barang tidak ditemukan.');
    }
    if (quantity <= 0) {
      throw const ItsbisaException('Jumlah harus lebih dari 0.');
    }
    if (quantity > need.remaining) {
      throw ItsbisaException(
        'Jumlah melebihi sisa kebutuhan (${need.remaining} ${need.unit}).',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final id = 'offer-${++_seq}';
    final trimmed = (note ?? '').trim();
    _demoOffers.insert(
      0,
      GoodsOffer(
        id: id,
        campaignId: campaignId,
        campaignTitle: demoCampaign.title,
        needId: need.id,
        itemName: need.itemName,
        unit: need.unit,
        quantity: quantity,
        status: GoodsOfferStatus.offered,
        message: trimmed.isEmpty ? null : trimmed,
        createdAt: DateTime.now(),
      ),
    );
    return id;
  }

  /// Semua tawaran barang milik donatur yang sedang login.
  static Future<List<GoodsOffer>> fetchMyOffers() async {
    if (!useDemoData) _notReady();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return List.of(_demoOffers);
  }

  /// Satu tawaran berdasarkan id.
  static Future<GoodsOffer?> fetchOffer(String id) async {
    if (!useDemoData) _notReady();
    await Future<void>.delayed(const Duration(milliseconds: 150));
    return _demoOffers.where((o) => o.id == id).firstOrNull;
  }
}