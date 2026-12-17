import 'package:flutter/material.dart';
import 'package:itsbisa/screens/auth/route_guard.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/models/donation.dart';
import 'package:itsbisa/screens/admin/admin_decision_page.dart';
import 'package:itsbisa/screens/admin/admin_disbursement_review_page.dart';
import 'package:itsbisa/screens/admin/admin_page.dart';
import 'package:itsbisa/screens/admin/admin_review_page.dart';
import 'package:itsbisa/screens/auth/auth_gate.dart';
import 'package:itsbisa/screens/barang/goods_campaign_detail_page.dart';
import 'package:itsbisa/screens/barang/goods_distribution_pages.dart';
import 'package:itsbisa/screens/barang/goods_donor_pages.dart';
import 'package:itsbisa/screens/barang/goods_owner_pages.dart';
import 'package:itsbisa/screens/campaign/campaign_detail_page.dart';
import 'package:itsbisa/screens/campaign/create_campaign_type_page.dart';
import 'package:itsbisa/screens/campaign/disbursement_page.dart';
import 'package:itsbisa/screens/campaign/donation_form_page.dart';
import 'package:itsbisa/screens/campaign/donation_success_page.dart';
import 'package:itsbisa/screens/campaign/fund_report_page.dart';
import 'package:itsbisa/screens/campaign/fund_report_preview_page.dart';
import 'package:itsbisa/screens/campaign/manage_campaign_page.dart';
import 'package:itsbisa/screens/campaign/my_campaigns_page.dart';
import 'package:itsbisa/screens/campaign/payment_status_page.dart';
import 'package:itsbisa/screens/campaign/submit_campaign_page.dart';
import 'package:itsbisa/screens/campaign/submit_review_page.dart';
import 'package:itsbisa/screens/notifikasi/notifications_page.dart';
import 'package:itsbisa/screens/profil/badges_page.dart';
import 'package:itsbisa/screens/riwayat/donation_detail_page.dart';
import 'package:itsbisa/screens/splash/splash_page.dart';

/// Semua nama rute ITSbisa ada di sini.
/// Cara pindah halaman: Navigator.pushNamed(context, AppRoutes.notifications);
/// Kode Figma di komentar = frame di halaman "ITSBisa_sandbox_codex w13".
class AppRoutes {
  AppRoutes._();

  static const splash = '/'; // halaman pertama saat aplikasi dibuka
  static const authGate = '/masuk'; // login, atau Home kalau sudah login
  static const notifications = '/notifikasi';

  // Penggalang (Proses A)
  static const createCampaign = '/kampanye/baru'; // S03.01 pilih jenis bantuan
  static const submitCampaign = '/kampanye/ajukan'; // S03.02 informasi kampanye
  static const submitReview =
      '/kampanye/ajukan/tinjau'; // S03.06 (SubmitReviewArgs)
  static const myCampaigns = '/kampanye/saya'; // S03.08
  static const manageCampaign =
      '/kampanye/kelola'; // S03.09 + S07.04 (Campaign)
  static const disbursement =
      '/kampanye/pencairan'; // S08.01 / S08.02 (Campaign)
  static const fundReport = '/kampanye/laporan'; // S08.06 (Campaign)
  static const fundReportPreview =
      '/kampanye/laporan/tinjau'; // S08.07 (ReportDraft)

  // Donatur (Proses B)
  // UC05 - Donation/detail (Campaign)
  static const campaignDetail = '/kampanye/detail';
  static const donationForm = '/donasi/form'; // S05.01 (Campaign)
  static const paymentStatus = '/donasi/status'; // S05.04 (PaymentArgs)
  static const donationSuccess = '/donasi/berhasil'; // 101:5873 (PaymentArgs)
  static const donationDetail = '/donasi/detail'; // S05.07 (DonationRef)
  // Donasi barang (F15, F16) dan lencana (F17)
  static const goodsNeeds = '/barang/kebutuhan'; // form kebutuhan (Satya)
  static const goodsManage = '/barang/kelola'; // (Campaign) tawaran masuk (Satya)
  static const goodsOffer = '/barang/tawar'; // (Campaign) tawarkan barang (Thoriq)
  static const goodsOfferDetail = '/barang/tawaran'; // (String id) (Thoriq)
  static const goodsDistribution = '/barang/penyaluran'; // (Campaign) (Lafrel)
  static const goodsReport = '/barang/laporan'; // (Campaign) (Lafrel)
  static const badges = '/profil/lencana'; // daftar lencana (Adiba)
  // Admin
  static const admin = '/admin'; // S04.01
  static const adminCampaignQueue = '/admin/kampanye'; // S04.02
  static const adminReview = '/admin/kampanye/tinjau'; // S04.03 (Campaign)
  static const adminDecision =
      '/admin/kampanye/keputusan'; // S04.05 (DecisionArgs)
  static const adminDisbursementQueue = '/admin/pencairan'; // S08.03
  static const adminDisbursementReview =
      '/admin/pencairan/periksa'; // S08.04 (Disbursement)

  /// Rute tanpa data tambahan.
  static Map<String, WidgetBuilder> get routes =>
      <String, WidgetBuilder>{
        splash: (_) => const SplashPage(),
        authGate: (_) => const AuthGate(),
        notifications: (_) => const NotificationsPage(),
        goodsNeeds: (_) => const GoodsNeedsFormPage(),
        badges: (_) => const BadgesPage(),
        createCampaign: (_) => const CreateCampaignTypePage(),
        submitCampaign: (_) => const SubmitCampaignPage(),
        myCampaigns: (_) => const MyCampaignsPage(),
        admin: (_) => const AdminPage(),
        adminCampaignQueue: (_) => const AdminCampaignQueuePage(),
        adminDisbursementQueue: (_) => const AdminDisbursementQueuePage(),
      }.map(
        (name, builder) => MapEntry(
          name,
          (context) => name == splash || name == authGate
              ? builder(context)
              : RouteGuard(
                  adminOnly: name.startsWith('/admin'),
                  child: builder(context),
                ),
        ),
      );

  /// Rute yang membawa objek lewat `arguments`, contoh:
  /// Navigator.pushNamed(context, AppRoutes.campaignDetail, arguments: campaign);
  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final args = settings.arguments;
    final Widget? page = switch ((settings.name, args)) {
      (campaignDetail, Campaign c) =>
      c.isMoney
          ? CampaignDetailPage(campaign: c)
          : GoodsCampaignDetailPage(campaign: c),
      (donationForm, Campaign c) => DonationFormPage(campaign: c),
      (manageCampaign, Campaign c) => ManageCampaignPage(campaign: c),
      (disbursement, Campaign c) => DisbursementPage(campaign: c),
      (fundReport, Campaign c) => FundReportPage(campaign: c),
      (adminReview, Campaign c) => AdminReviewPage(campaign: c),
      (paymentStatus, PaymentArgs a) => PaymentStatusPage(args: a),
      (donationSuccess, PaymentArgs a) => DonationSuccessPage(args: a),
      (donationDetail, DonationRef r) => DonationDetailPage(donationId: r.id),
      (submitReview, SubmitReviewArgs a) => SubmitReviewPage(args: a),
      (goodsManage, Campaign c) => GoodsManagePage(campaign: c),
      (goodsOffer, Campaign c) => GoodsOfferPage(campaign: c),
      (goodsOfferDetail, String id) => GoodsOfferDetailPage(offerId: id),
      (goodsDistribution, Campaign c) => GoodsDistributionPage(campaign: c),
      (goodsReport, Campaign c) => GoodsReportPage(campaign: c),
      (fundReportPreview, ReportDraft d) => FundReportPreviewPage(draft: d),
      (adminDecision, DecisionArgs a) => AdminDecisionPage(args: a),
      (adminDisbursementReview, Disbursement d) => AdminDisbursementReviewPage(
        disbursement: d,
      ),
      _ => null,
    };
    if (page == null) return null;
// Kampanye dana hanya membuka halaman dana, kampanye barang hanya halaman
    // barang. Detail kampanye dan tinjauan admin boleh untuk keduanya.
    if (args is Campaign) {
      const goodsPages = [
        goodsManage,
        goodsOffer,
        goodsDistribution,
        goodsReport,
      ];
      const moneyPages = [
        donationForm,
        manageCampaign,
        disbursement,
        fundReport,
      ];
      if (args.isMoney && goodsPages.contains(settings.name)) return null;
      if (!args.isMoney && moneyPages.contains(settings.name)) return null;
    }
    final ownerOnly = [
      manageCampaign,
      disbursement,
      fundReport,
      goodsManage,
      goodsDistribution,
    ].contains(settings.name);
    return MaterialPageRoute(
      settings: settings,
      builder: (_) => RouteGuard(
        adminOnly: settings.name?.startsWith('/admin') ?? false,
        ownerId: ownerOnly && args is Campaign
            ? args.ownerId
            : args is ReportDraft
            ? args.campaign.ownerId
            : null,
        child: page,
      ),
    );
  }
}
