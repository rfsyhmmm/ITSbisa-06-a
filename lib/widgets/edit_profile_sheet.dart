import 'package:flutter/material.dart';

import 'package:itsbisa/services/supabase_errors.dart';
import 'package:itsbisa/theme/app_colors.dart';
import 'package:itsbisa/widgets/app_text_field.dart';
import 'package:itsbisa/widgets/async_states.dart';
import 'package:itsbisa/widgets/primary_button.dart';

/// Bottom sheet untuk mengubah data profil pengguna (S01.05 -> Ubah Profil).
/// Saat ini bekerja secara lokal/statis jika [onSave] tidak diisi, dan siap
/// dihubungkan ke backend dengan meneruskan callback [onSave].
class EditProfileSheet extends StatefulWidget {
  const EditProfileSheet({
    super.key,
    required this.initialName,
    required this.email,
    this.onSave,
  });

  final String initialName;
  final String email;
  final Future<void> Function(String fullName)? onSave;

  static Future<String?> show(
    BuildContext context, {
    required String initialName,
    required String email,
    Future<void> Function(String fullName)? onSave,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => EditProfileSheet(
        initialName: initialName,
        email: email,
        onSave: onSave,
      ),
    );
  }

  @override
  State<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);
  late final _email = TextEditingController(text: widget.email);
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  String? _validateName(String? value) =>
      (value == null || value.trim().isEmpty) ? 'Nama wajib diisi' : null;

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final trimmed = _name.text.trim();
    setState(() => _saving = true);
    try {
      if (widget.onSave != null) {
        await widget.onSave!(trimmed);
      }
      if (mounted) Navigator.pop(context, trimmed);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Ubah Profil',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Nama lengkap',
                hint: 'Contoh: Sahabat ITS',
                controller: _name,
                validator: _validateName,
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Email ITS',
                controller: _email,
                enabled: false,
              ),
              const SizedBox(height: 6),
              const Text(
                'Email mengikuti akun ITS yang sedang masuk.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              PrimaryButton(
                label: 'Simpan',
                isLoading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
