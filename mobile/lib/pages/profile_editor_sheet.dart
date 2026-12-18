import 'package:material_ui/material_ui.dart';

import '../core/error_message.dart';
import '../core/theme/app_theme.dart';
import '../core/validation/input_validation.dart';
import '../data/repositories/safar_repository.dart';

class ProfileEditorSheet extends StatefulWidget {
  const ProfileEditorSheet({
    required this.role,
    required this.profile,
    required this.jamaah,
    required this.repository,
    super.key,
  });

  final String role;
  final Map<String, dynamic> profile;
  final Map<String, dynamic>? jamaah;
  final SafarRepository repository;

  @override
  State<ProfileEditorSheet> createState() => _ProfileEditorSheetState();
}

class _ProfileEditorSheetState extends State<ProfileEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _passport;
  late final TextEditingController _birthDate;
  String _gender = 'Laki-laki';
  bool _saving = false;
  String? _error;

  bool get _isJamaah => widget.role == 'jamaah';

  bool get _hasJamaahRow =>
      _isJamaah && widget.jamaah != null && widget.jamaah!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    final jamaah = widget.jamaah ?? const <String, dynamic>{};
    _name = TextEditingController(text: _text(profile['full_name']));
    _phone = TextEditingController(
      text: _firstNonEmpty(_text(jamaah['phone']), _text(profile['phone'])),
    );
    _address = TextEditingController(text: _text(jamaah['address']));
    _passport = TextEditingController(text: _text(jamaah['passport_number']));
    _birthDate = TextEditingController(text: _dateText(jamaah['birth_date']));
    final gender = _text(jamaah['gender']);
    if (gender == 'Laki-laki' || gender == 'Perempuan') {
      _gender = gender;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _passport.dispose();
    _birthDate.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    var initial = DateTime.tryParse(_birthDate.text.trim());
    if (initial == null || initial.isAfter(todayDate)) {
      initial = DateTime(1995, 1, 1);
    }
    if (initial.isBefore(DateTime(1900, 1, 1))) {
      initial = DateTime(1900, 1, 1);
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900, 1, 1),
      lastDate: todayDate,
      helpText: 'Pilih tanggal lahir',
    );
    if (picked == null) return;
    _birthDate.text =
        '${picked.year.toString().padLeft(4, '0')}-'
        '${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final message = await widget.repository.updateMyProfile(
        fullName: _name.text.trim(),
        phone: _phone.text.trim(),
        address: _hasJamaahRow ? _address.text.trim() : null,
        passportNumber: _hasJamaahRow ? _passport.text.trim() : null,
        gender: _hasJamaahRow ? _gender : null,
        birthDate: _hasJamaahRow ? _birthDate.text.trim() : null,
        includeJamaahData: _hasJamaahRow,
      );
      if (!mounted) return;
      Navigator.of(context).pop(message);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: height * 0.88,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 8, 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Edit profil',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Nama dan nomor telepon dapat diperbarui langsung.',
                          style: TextStyle(fontSize: 12, color: AppTheme.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_isJamaah && !_hasJamaahRow) ...[
                        const _ProfileNotice(
                          message:
                              'Data kependudukan (NIK, paspor, alamat, jenis '
                              'kelamin, tanggal lahir) akan diminta saat Anda '
                              'mengajukan booking paket pertama.',
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _name,
                        enabled: !_saving,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nama lengkap *',
                        ),
                        validator: (value) =>
                            InputValidation.fullName(value ?? ''),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _phone,
                        enabled: !_saving,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Nomor telepon / WhatsApp *',
                          hintText: 'Contoh: 081234567890',
                        ),
                        validator: (value) =>
                            InputValidation.phoneNumber(value ?? ''),
                      ),
                      if (_hasJamaahRow) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: _text(widget.jamaah!['nik']),
                          enabled: false,
                          decoration: const InputDecoration(
                            labelText: 'NIK (permanen)',
                            helperText:
                                'NIK tidak dapat diubah dari menu profil.',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _passport,
                          enabled: !_saving,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Nomor paspor (opsional)',
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _gender,
                          decoration: const InputDecoration(
                            labelText: 'Jenis kelamin *',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'Laki-laki',
                              child: Text('Laki-laki'),
                            ),
                            DropdownMenuItem(
                              value: 'Perempuan',
                              child: Text('Perempuan'),
                            ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) => setState(
                                  () => _gender = value ?? 'Laki-laki',
                                ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _birthDate,
                          readOnly: true,
                          enabled: !_saving,
                          onTap: _saving ? null : _pickBirthDate,
                          decoration: const InputDecoration(
                            labelText: 'Tanggal lahir',
                            hintText: 'Pilih tanggal',
                            suffixIcon: Icon(
                              Icons.calendar_today_outlined,
                              size: 18,
                            ),
                          ),
                          validator: (value) =>
                              InputValidation.birthDate(value ?? ''),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _address,
                          enabled: !_saving,
                          maxLines: 3,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Alamat lengkap domisili *',
                          ),
                          validator: (value) => (value ?? '').trim().isEmpty
                              ? 'Alamat lengkap domisili wajib diisi.'
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error case final errorMessage?) ...[
                      Text(
                        errorMessage,
                        style: const TextStyle(
                          color: AppTheme.danger,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined, size: 18),
                      label: Text(
                        _saving ? 'Menyimpan...' : 'Simpan perubahan',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileNotice extends StatelessWidget {
  const _ProfileNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppTheme.warningSurface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppTheme.warningBorder),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.info_outline_rounded,
          size: 17,
          color: AppTheme.warningText,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: AppTheme.warningText,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ),
      ],
    ),
  );
}

String _text(dynamic value) => value == null ? '' : '$value';

String _firstNonEmpty(String first, String fallback) =>
    first.trim().isNotEmpty ? first : fallback;

String _dateText(dynamic value) {
  final text = _text(value).trim();
  if (text.length >= 10) return text.substring(0, 10);
  return text;
}
