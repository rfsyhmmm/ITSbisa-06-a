import 'dart:async';

import 'package:flutter/material.dart';

import 'package:itsbisa/models/campaign_extras.dart';
import 'package:itsbisa/routes/app_routes.dart';
import 'package:itsbisa/screens/campaign/submit_review_page.dart';
import 'package:itsbisa/services/campaign_service.dart';
import 'package:itsbisa/services/file_pick_service.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/utils/formatters.dart';
import 'package:itsbisa/utils/parse.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/image_preview_dialog.dart';
import 'package:itsbisa/widgets/its_ui.dart';
import 'package:itsbisa/widgets/payout_sheet.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Figma S03.02 "Informasi Kampanye" (F05): informasi utama, penerima, dokumen.
/// "Tinjau Pengajuan" membuka S03.06; pengajuan dikirim dari halaman tinjau.
/// Dengan `arguments: 'goods'` (Bantuan Barang): tanpa target rupiah dan rekening,
/// lalu lanjut ke S03.04 Kebutuhan Barang sebelum tinjauan.
class SubmitCampaignPage extends StatefulWidget {
  const SubmitCampaignPage({super.key});

  @override
  State<SubmitCampaignPage> createState() => _SubmitCampaignPageState();
}

class _SubmitCampaignPageState extends State<SubmitCampaignPage> {
  static const _recipientTypes = [
    'Mahasiswa',
    'Keluarga mahasiswa',
    'Tenaga kependidikan',
    'Organisasi',
    'Lainnya',
  ];

  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _story = TextEditingController();
  final _target = TextEditingController();
  final _recipientName = TextEditingController();
  final _identity = TextEditingController();
  final _phone = TextEditingController();

  List<CampaignCategory> _categories = const [];
  PayoutInfo? _payout;
  String? _categoryId;
  DateTime? _deadline;
  bool _isSelf = true;
  String _recipientType = _recipientTypes.first;
  PickedFile? _cover;
  PickedFile? _consent;
  final List<PickedFile> _documents = [];
  bool _loading = true;
  Object? _loadError;
  Timer? _saveTimer;
  bool _autosaveReady = false;
  bool _submitted = false;
  bool _navigating = false;
  final DateTime _formStartedAt = DateTime.now();

  bool get _isGoods => ModalRoute.of(context)?.settings.arguments == 'goods';

  @override
  void initState() {
    super.initState();
    for (final c in _textControllers) {
      c.addListener(_scheduleSave);
    }
    _load();
  }

  List<TextEditingController> get _textControllers => [
    _title,
    _story,
    _target,
    _recipientName,
    _identity,
    _phone,
  ];

  @override
  void dispose() {
    _saveTimer?.cancel();
    for (final c in _textControllers) {
      c.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ draf otomatis
  String get _type => _isGoods ? 'goods' : 'money';

  bool get _hasContent =>
      _title.text.trim().isNotEmpty ||
      _story.text.trim().isNotEmpty ||
      _target.text.trim().isNotEmpty ||
      _identity.text.trim().isNotEmpty ||
      _phone.text.trim().isNotEmpty ||
      _categoryId != null ||
      _deadline != null;

  Map<String, dynamic> _payload() => {
    'title': _title.text,
    'story': _story.text,
    'target_amount': parseRupiah(_target.text),
    'category_id': _categoryId,
    'deadline': _deadline?.toUtc().toIso8601String(),
    'is_self': _isSelf,
    'recipient_type': _recipientType,
    'recipient_name': _recipientName.text,
    'identity_number': _identity.text,
    'contact_phone': _phone.text,
  };

  void _scheduleSave() {
    if (!_autosaveReady) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 1500), _saveDraft);
  }

  /// Simpan diam-diam; kegagalan tidak boleh mengganggu pengisian form.
  Future<void> _saveDraft() async {
    _saveTimer?.cancel();
    if (!mounted || !_autosaveReady || !_hasContent) return;
    final type = _type;
    if (!CampaignService.shouldSaveDraft(
      type: type,
      formStartedAt: _formStartedAt,
    )) {
      return;
    }
    final payload = _payload();
    try {
      await CampaignService.saveFormDraft(
        type,
        payload,
        formStartedAt: _formStartedAt,
      );
    } catch (_) {}
  }

  Future<bool> _restoreDraft() async {
    try {
      final draft = await CampaignService.fetchFormDraft(_type);
      if (draft == null || !mounted) return false;
      final m = draft.payload;
      _title.text = (m['title'] as String?) ?? '';
      _story.text = (m['story'] as String?) ?? '';
      final target = (m['target_amount'] as num?)?.toInt() ?? 0;
      _target.text = target > 0 ? formatThousands(target) : '';
      _isSelf = (m['is_self'] as bool?) ?? true;
      final type = m['recipient_type'] as String?;
      if (type != null && _recipientTypes.contains(type)) _recipientType = type;
      final name = (m['recipient_name'] as String?) ?? '';
      if (name.isNotEmpty) _recipientName.text = name;
      _identity.text = (m['identity_number'] as String?) ?? '';
      _phone.text = (m['contact_phone'] as String?) ?? '';
      final cat = m['category_id'] as String?;
      if (cat != null && _categories.any((c) => c.id == cat)) _categoryId = cat;
      final dl = asDate(m['deadline'])?.toLocal();
      if (dl != null && dl.isAfter(DateTime.now())) _deadline = dl;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<Object>([
        CampaignService.fetchCategories(),
        CampaignService.fetchMyProfile(),
      ]);
      if (!mounted) return;
      _categories = results[0] as List<CampaignCategory>;
      _payout = results[1] as PayoutInfo;
      final restored = _autosaveReady ? false : await _restoreDraft();
      if (!mounted) return;
      setState(() {
        if (_isSelf && _recipientName.text.isEmpty) {
          _recipientName.text = _payout?.fullName ?? '';
        }
      });
      _autosaveReady = true;
      // Berkas tidak ikut tersimpan di draf, jadi ingatkan untuk unggah ulang.
      if (restored) {
        showSnack(
          context,
          'Draf pengajuan dipulihkan. Unggah ulang foto sampul dan dokumen.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editPayout() async {
    if (!await PayoutSheet.show(context, _payout)) return;
    final info = await CampaignService.fetchMyProfile();
    if (mounted) setState(() => _payout = info);
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? now.add(const Duration(days: 30)),
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 180)),
      helpText: 'Tenggat kampanye',
    );
    if (picked != null && mounted) {
      setState(
        () =>
            _deadline = DateTime(picked.year, picked.month, picked.day, 23, 59),
      );
      _scheduleSave();
    }
  }

  Future<void> _pick(
    Future<PickedFile?> Function() picker,
    void Function(PickedFile) onPicked,
  ) async {
    try {
      final file = await picker();
      if (file != null && mounted) setState(() => onPicked(file));
    } catch (e) {
      if (mounted) {
        showSnack(context, e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  String? _required(String? v, [String message = 'Wajib diisi']) =>
      (v == null || v.trim().isEmpty) ? message : null;

  String? _validateTarget(String? v) {
    final raw = (v ?? '').trim();
    if (raw.isEmpty) return 'Target dana wajib diisi';
    final amount = parseRupiah(raw);
    if (amount <= 0) return 'Target dana harus lebih dari Rp0';
    if (amount < 50000) return 'Target dana minimal Rp50.000';
    return null;
  }

  String? _validateStory(String? v) {
    final text = (v ?? '').trim();
    if (text.isEmpty) return 'Cerita kampanye wajib diisi';
    if (text.length < 30) return 'Cerita kampanye minimal 30 karakter';
    return null;
  }

  String? _validatePhone(String? v) {
    final raw = (v ?? '').trim();
    if (raw.isEmpty) return null;
    if (!RegExp(r'^\+?[0-9\s\-]+$').hasMatch(raw)) {
      return 'Format nomor HP tidak valid';
    }
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 9 || digits.length > 15) {
      return 'Nomor HP harus terdiri dari 9–15 digit';
    }
    return null;
  }

  String? get _deadlineError {
    if (_deadline == null) return 'Tenggat kampanye wajib dipilih';
    if (!_deadline!.isAfter(DateTime.now())) {
      return 'Tenggat kampanye harus lebih dari hari ini';
    }
    return null;
  }

  Future<void> _review() async {
    if (_navigating) return;
    if (!_submitted) setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) {
      showSnack(context, 'Periksa kembali isian yang belum valid');
      return;
    }
    String? problem = _deadlineError;
    if (problem == null && _documents.isEmpty) {
      problem = 'Unggah minimal satu dokumen pendukung';
    } else if (problem == null && !_isSelf && _consent == null) {
      problem = 'Unggah surat persetujuan penerima';
    } else if (problem == null && !_isGoods && !(_payout?.isComplete ?? false)) {
      problem = 'Lengkapi rekening pencairan terlebih dahulu';
    }
    if (problem != null) {
      showSnack(context, problem);
      return;
    }

    final draft = CampaignDraft(
      categoryId: _categoryId!,
      title: _title.text,
      story: _story.text,
      targetAmount: _isGoods ? 0 : parseRupiah(_target.text),
      deadline: _deadline!,
      isSelf: _isSelf,
      recipientType: _isSelf ? 'Diri sendiri' : _recipientType,
      recipientName: _recipientName.text,
      identityNumber: _identity.text,
      contactPhone: _phone.text,
      cover: _cover,
      documents: [for (final d in _documents) (type: 'pendukung', file: d)],
      consent: _isSelf ? null : _consent,
      campaignType: _isGoods ? 'goods' : 'money',
    );
    _saveTimer?.cancel();
    setState(() => _navigating = true);
    try {
      await Navigator.pushNamed(
        context,
        _isGoods ? AppRoutes.goodsNeeds : AppRoutes.submitReview,
        arguments: SubmitReviewArgs(
          draft: draft,
          categoryName: _categories.firstWhere((c) => c.id == _categoryId).name,
          organizer: _payout?.fullName ?? '',
        ),
      );
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _loadError != null) {
      return ItsPage(
        title: 'Informasi Kampanye',
        children: [
          if (_loadError != null)
            ErrorRetry(error: _loadError!, onRetry: _load)
          else
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      );
    }

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop &&
            CampaignService.shouldSaveDraft(
              type: _type,
              formStartedAt: _formStartedAt,
            )) {
          _saveDraft();
        }
      },
      child: Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      // Pesan error lama langsung hilang begitu kolom diperbaiki.
      onChanged: () {
        if (_submitted) _formKey.currentState?.validate();
      },
      child: ItsPage(
        title: 'Informasi Kampanye',
        bottom: PrimaryButton(
          label: _isGoods ? 'Lanjut ke Kebutuhan Barang' : 'Tinjau Pengajuan',
          isLoading: _navigating,
          onPressed: _review,
        ),
        children: [
          const ItsHeadline('Ceritakan kebutuhan Anda'),
          InfoCard(
            title: 'Informasi utama',
            children: [
              const FieldLabel('Judul kampanye'),
              TextFormField(
                controller: _title,
                maxLength: 150,
                decoration: const InputDecoration(
                  hintText: 'Contoh: Dukungan UKT mahasiswa ITS',
                  counterText: '',
                ),
                validator: (v) => _required(v, 'Judul kampanye wajib diisi'),
              ),
              const FieldLabel('Kategori'),
              DropdownButtonFormField<String>(
                initialValue: _categoryId,
                hint: const Text('Pilih kategori bantuan'),
                items: [
                  for (final c in _categories)
                    DropdownMenuItem(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) {
                  setState(() => _categoryId = v);
                  _scheduleSave();
                },
                validator: (v) =>
                    v == null ? 'Kategori bantuan wajib dipilih' : null,
              ),
              const SizedBox(height: 12),
              _CoverTile(
                file: _cover,
                onPick: () =>
                    _pick(FilePickService.pickImage, (f) => _cover = f),
                onRemove: () => setState(() => _cover = null),
              ),
              if (!_isGoods) const FieldLabel('Target dana'),
              if (!_isGoods) TextFormField(
                controller: _target,
                keyboardType: TextInputType.number,
                inputFormatters: [ThousandsInputFormatter()],
                decoration: const InputDecoration(
                  prefixText: 'Rp ',
                  hintText: '0',
                ),
                validator: _validateTarget,
              ),
              const FieldLabel('Tenggat kampanye'),
              InkWell(
                onTap: _pickDeadline,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: InputDecoration(
                    suffixIcon: const Icon(Icons.event),
                    errorText: _submitted ? _deadlineError : null,
                  ),
                  child: Text(
                    _deadline == null
                        ? 'Pilih tanggal berakhir'
                        : formatDate(_deadline),
                    style: TextStyle(
                      color: _deadline == null
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
              const FieldLabel('Cerita kampanye'),
              TextFormField(
                controller: _story,
                maxLines: 5,
                decoration: const InputDecoration(
                  hintText: 'Jelaskan latar belakang, kebutuhan, dan rencana penggunaan bantuan.',
                ),
                validator: _validateStory,
              ),
            ],
          ),
          InfoCard(
            title: 'Penerima bantuan',
            children: [
              const FieldLabel('Pengajuan untuk'),
              DropdownButtonFormField<bool>(
                initialValue: _isSelf,
                items: const [
                  DropdownMenuItem(value: true, child: Text('Diri sendiri')),
                  DropdownMenuItem(value: false, child: Text('Orang lain')),
                ],
                onChanged: (v) {
                  setState(() {
                    _isSelf = v ?? true;
                    _recipientName.text = _isSelf
                        ? (_payout?.fullName ?? '')
                        : '';
                  });
                  _scheduleSave();
                },
              ),
              if (!_isSelf) ...[
                const FieldLabel('Hubungan / jenis penerima'),
                DropdownButtonFormField<String>(
                  initialValue: _recipientType,
                  items: [
                    for (final t in _recipientTypes)
                      DropdownMenuItem(value: t, child: Text(t)),
                  ],
                  onChanged: (v) {
                    setState(() => _recipientType = v ?? _recipientTypes.first);
                    _scheduleSave();
                  },
                ),
              ],
              const FieldLabel('Nama penerima'),
              TextFormField(
                controller: _recipientName,
                decoration: const InputDecoration(
                  hintText: 'Masukkan nama penerima',
                ),
                validator: (v) => _required(v, 'Nama penerima wajib diisi'),
              ),
              const FieldLabel('Identitas penerima'),
              TextFormField(
                controller: _identity,
                decoration: const InputDecoration(
                  hintText: 'NRP / NIP atau identitas terkait',
                ),
              ),
              const FieldLabel('No. HP penerima (opsional)'),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  hintText: 'Contoh: 081234567890',
                ),
                validator: _validatePhone,
              ),
              const SizedBox(height: 8),
              const CardText(
                'Jika mewakili orang lain, sertakan surat persetujuan penerima.',
                muted: true,
              ),
            ],
          ),
          InfoCard(
            title: 'Dokumen pendukung',
            children: [
              UploadTile(
                title: 'Unggah dokumen',
                caption: 'Lampirkan dokumen yang mendukung kebutuhan kampanye (JPG, PNG, PDF).',
                onTap: () =>
                    _pick(FilePickService.pickDocument, _documents.add),
                files: [
                  for (var i = 0; i < _documents.length; i++)
                    (
                      name: _documents[i].name,
                      onRemove: () => setState(() => _documents.removeAt(i)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              UploadTile(
                title: 'Surat persetujuan',
                caption: 'Wajib untuk pengajuan atas nama orang lain.',
                onTap: () =>
                    _pick(FilePickService.pickDocument, (f) => _consent = f),
                files: [
                  if (_consent != null)
                    (
                      name: _consent!.name,
                      onRemove: () => setState(() => _consent = null),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const CardText(
                'Dokumen hanya digunakan untuk pemeriksaan admin dan tidak ditampilkan kepada publik.',
                muted: true,
              ),
            ],
          ),
          if (!_isGoods) InfoCard(
            title: 'Rekening pencairan',
            children: [
              PayoutCard(info: _payout, onEdit: _editPayout),
              const SizedBox(height: 8),
              const CardText(
                'Rekening bersifat privat dan dipakai saat pencairan dana.',
                muted: true,
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }
}

/// Kotak "+ Foto sampul" (berubah menjadi pratinjau setelah dipilih).
class _CoverTile extends StatelessWidget {
  const _CoverTile({
    required this.file,
    required this.onPick,
    required this.onRemove,
  });

  final PickedFile? file;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    if (file == null) {
      return UploadTile(
        title: 'Foto sampul',
        caption: 'Gunakan foto yang menggambarkan kebutuhan penerima.',
        onTap: onPick,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        children: [
          TappableImagePreview(
            borderRadius: BorderRadius.zero,
            onTap: () => ImagePreviewDialog.showMemory(
              context,
              file!.bytes,
              title: 'Pratinjau foto sampul',
            ),
            child: Image.memory(
              file!.bytes,
              height: 150,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: IconButton.filled(
              onPressed: onRemove,
              icon: const Icon(Icons.close),
              style: IconButton.styleFrom(backgroundColor: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }
}
