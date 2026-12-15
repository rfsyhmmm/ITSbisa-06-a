import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:itsbisa/models/campaign.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/widgets/async_states.dart';

/// Menyusun teks ringkasan kampanye yang rapi untuk dibagikan.
String buildCampaignShareText(Campaign campaign) {
  final typeLabel = campaign.isMoney ? 'Bantuan Dana' : 'Bantuan Barang';
  final title = campaign.title.trim();
  final organizer = campaign.organizer.trim();
  final category = campaign.category.trim();

  final lines = <String>[
    'Yuk bantu kampanye di ITSbisa!',
    '',
    if (title.isNotEmpty) title,
    if (category.isNotEmpty) 'Jenis: $typeLabel ($category)' else 'Jenis: $typeLabel',
    if (organizer.isNotEmpty) 'Penggalang: $organizer',
    if (campaign.isMoney && campaign.targetAmount > 0)
      'Terkumpul: ${formatRupiah(campaign.collectedAmount)} dari ${formatRupiah(campaign.targetAmount)}',
    if (campaign.daysLeft > 0) 'Sisa waktu: ${campaign.daysLeft} hari',
    '',
    'Buka aplikasi ITSbisa untuk melihat detail kampanye dan ikut membantu.',
  ];
  return lines.join('\n');
}

/// Bottom sheet "Bagikan Kampanye" untuk kampanye Dana maupun Barang.
/// Memakai Clipboard bawaan Flutter dan url_launcher yang sudah tersedia.
class ShareCampaignSheet extends StatefulWidget {
  const ShareCampaignSheet({super.key, required this.campaign});

  final Campaign campaign;

  static Future<void> show(BuildContext context, Campaign campaign) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => ShareCampaignSheet(campaign: campaign),
      );

  @override
  State<ShareCampaignSheet> createState() => _ShareCampaignSheetState();
}

class _ShareCampaignSheetState extends State<ShareCampaignSheet> {
  bool _busy = false;

  late final String _message = buildCampaignShareText(widget.campaign);

  Future<void> _copyMessage() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Clipboard.setData(ClipboardData(text: _message));
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Pesan kampanye berhasil disalin')),
        );
    } catch (_) {
      if (mounted) {
        showSnack(context, 'Gagal menyalin pesan kampanye');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _launchChannel(Uri uri, String channelName) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) return;
      if (launched) {
        Navigator.pop(context);
      } else {
        showSnack(
          context,
          'Tidak dapat membuka $channelName. Anda dapat menyalin pesan kampanye.',
        );
      }
    } catch (_) {
      if (mounted) {
        showSnack(
          context,
          'Tidak dapat membuka $channelName. Anda dapat menyalin pesan kampanye.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _shareWhatsApp() {
    final uri = Uri.https('wa.me', '/', {'text': _message});
    _launchChannel(uri, 'WhatsApp');
  }

  void _shareEmail() {
    final title = widget.campaign.title.trim();
    final subject = title.isEmpty
        ? 'Bantu Kampanye di ITSbisa'
        : 'Bantu Kampanye ITSbisa: $title';
    final uri = Uri(
      scheme: 'mailto',
      queryParameters: {'subject': subject, 'body': _message},
    );
    _launchChannel(uri, 'aplikasi email');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.pop(context),
                ),
                const Expanded(
                  child: Text(
                    'Bagikan Kampanye',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navy,
                    ),
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                _message,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            _ShareActionTile(
              icon: Icons.copy_outlined,
              title: 'Salin Pesan Kampanye',
              subtitle: 'Tempel ke media sosial atau grup chat pilihan Anda',
              onTap: _busy ? null : _copyMessage,
            ),
            const SizedBox(height: 10),
            _ShareActionTile(
              icon: Icons.chat_outlined,
              title: 'Bagikan ke WhatsApp',
              subtitle: 'Kirim ringkasan kampanye melalui WhatsApp',
              onTap: _busy ? null : _shareWhatsApp,
            ),
            const SizedBox(height: 10),
            _ShareActionTile(
              icon: Icons.email_outlined,
              title: 'Bagikan lewat Email',
              subtitle: 'Kirim informasi kampanye melalui aplikasi email',
              onTap: _busy ? null : _shareEmail,
            ),
          ],
        ),
      ),
    );
  }
}

class _ShareActionTile extends StatelessWidget {
  const _ShareActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.primaryLight,
                foregroundColor: AppColors.primary,
                child: Icon(icon, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
