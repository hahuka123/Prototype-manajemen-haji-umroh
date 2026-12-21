import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/error_message.dart';
import '../core/theme/app_theme.dart';
import '../core/validation/travel_payload.dart';
import '../data/repositories/safar_repository.dart';

String _text(dynamic value) => value == null ? '' : '$value';

String _fmtDate(dynamic value) {
  final clean = _text(value).trim();
  if (clean.isEmpty) return '-';
  final parsed = DateTime.tryParse(clean);
  if (parsed == null) return clean;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
}

String _dateOnly(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

String _profileTone(String status) => switch (status) {
  'verified' => 'verified',
  'pending' => 'pending',
  'rejected' || 'suspended' => 'rejected',
  _ => 'neutral',
};

String _licenseTone(String status) => switch (status) {
  'verified' => 'verified',
  'pending' => 'pending',
  'rejected' || 'expired' || 'suspended' => 'rejected',
  _ => 'neutral',
};

/// Bagian halaman Profil untuk role Travel: formulir Informasi Biro
/// Perjalanan, unggah logo & dokumen legalitas, pengajuan verifikasi, serta
/// daftar & pengajuan izin PPIU/PIHK (selaras `ProfilVerifikasi.jsx` web).
class TravelProfileSection extends StatefulWidget {
  const TravelProfileSection({
    required this.repository,
    required this.profileId,
    required this.travel,
    required this.licenses,
    this.onChanged,
    super.key,
  });

  final SafarRepository repository;
  final String profileId;
  final Map<String, dynamic>? travel;
  final List<Map<String, dynamic>> licenses;
  final VoidCallback? onChanged;

  @override
  State<TravelProfileSection> createState() => _TravelProfileSectionState();
}

class _TravelProfileSectionState extends State<TravelProfileSection> {
  late final TextEditingController _name;
  late final TextEditingController _slug;
  late final TextEditingController _ppiu;
  late final TextEditingController _pihk;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  late final TextEditingController _description;

  final _licenseNumber = TextEditingController();
  final _issuedAt = TextEditingController();
  final _expiresAt = TextEditingController();
  String _licenseType = 'PPIU';
  String? _licenseFileName;
  Uint8List? _licenseBytes;

  bool _saving = false;
  bool _submittingVerify = false;
  bool _uploadingLogo = false;
  bool _uploadingLegal = false;
  bool _submittingLicense = false;
  String? _deletingLicenseId;
  String? _error;
  String? _licenseError;

  @override
  void initState() {
    super.initState();
    final travel = widget.travel ?? const <String, dynamic>{};
    _name = TextEditingController(text: _text(travel['name']));
    _slug = TextEditingController(text: _text(travel['slug']));
    _ppiu = TextEditingController(text: _text(travel['ppiu_number']));
    _pihk = TextEditingController(text: _text(travel['pihk_number']));
    _phone = TextEditingController(text: _text(travel['phone']));
    _email = TextEditingController(text: _text(travel['email']));
    _address = TextEditingController(text: _text(travel['address']));
    _description = TextEditingController(text: _text(travel['description']));
  }

  @override
  void dispose() {
    _name.dispose();
    _slug.dispose();
    _ppiu.dispose();
    _pihk.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _description.dispose();
    _licenseNumber.dispose();
    _issuedAt.dispose();
    _expiresAt.dispose();
    super.dispose();
  }

  void _notify(String message) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(content: Text(message)));
    widget.onChanged?.call();
  }

  Future<void> _saveProfile() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final payload = <String, dynamic>{
      'name': _name.text,
      'slug': _slug.text,
      'ppiu_number': _ppiu.text,
      'pihk_number': _pihk.text,
      'phone': _phone.text,
      'email': _email.text,
      'address': _address.text,
      'description': _description.text,
    };
    final isCreate = widget.travel == null;
    try {
      if (isCreate) {
        await widget.repository.createMyTravel(
          profileId: widget.profileId,
          payload: payload,
        );
      } else {
        await widget.repository.updateMyTravel(
          profileId: widget.profileId,
          payload: payload,
        );
      }
      if (!mounted) return;
      setState(() => _saving = false);
      _notify(
        isCreate
            ? 'Profil Travel berhasil dibuat.'
            : 'Profil Travel berhasil diperbarui.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(error);
      });
    }
  }

  Future<void> _submitVerification() async {
    if (_submittingVerify) return;
    setState(() {
      _submittingVerify = true;
      _error = null;
    });
    try {
      await widget.repository.submitTravelForVerification(
        profileId: widget.profileId,
      );
      if (!mounted) return;
      setState(() => _submittingVerify = false);
      _notify('Pengajuan verifikasi berhasil dikirim.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submittingVerify = false;
        _error = friendlyError(error);
      });
    }
  }

  Future<({String name, Uint8List bytes})?> _pickFile(
    List<String> extensions,
  ) async {
    final selected = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (selected == null) return null;
    final bytes = await selected.readAsBytes();
    return (name: selected.name, bytes: bytes);
  }

  Future<void> _uploadLogo() async {
    if (_uploadingLogo) return;
    if (widget.travel == null) {
      setState(
        () => _error = 'Simpan profil Travel terlebih dahulu sebelum mengunggah logo.',
      );
      return;
    }
    setState(() {
      _uploadingLogo = true;
      _error = null;
    });
    try {
      final picked = await _pickFile(const ['jpg', 'jpeg', 'png', 'webp']);
      if (picked == null) {
        if (mounted) setState(() => _uploadingLogo = false);
        return;
      }
      validateTravelFile(
        kind: 'logo',
        fileName: picked.name,
        size: picked.bytes.length,
      );
      await widget.repository.uploadTravelLogo(
        profileId: widget.profileId,
        fileName: picked.name,
        bytes: picked.bytes,
      );
      if (!mounted) return;
      setState(() => _uploadingLogo = false);
      _notify('Logo Travel berhasil diperbarui.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _uploadingLogo = false;
        _error = friendlyError(error);
      });
    }
  }

  Future<void> _uploadLegal() async {
    if (_uploadingLegal) return;
    if (widget.travel == null) {
      setState(
        () => _error =
            'Simpan profil Travel terlebih dahulu sebelum mengunggah dokumen legalitas.',
      );
      return;
    }
    setState(() {
      _uploadingLegal = true;
      _error = null;
    });
    try {
      final picked = await _pickFile(const ['jpg', 'jpeg', 'png', 'pdf']);
      if (picked == null) {
        if (mounted) setState(() => _uploadingLegal = false);
        return;
      }
      validateTravelFile(
        kind: 'legal',
        fileName: picked.name,
        size: picked.bytes.length,
      );
      await widget.repository.uploadTravelLegalDocument(
        profileId: widget.profileId,
        fileName: picked.name,
        bytes: picked.bytes,
      );
      if (!mounted) return;
      setState(() => _uploadingLegal = false);
      _notify('Dokumen legalitas berhasil diunggah.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _uploadingLegal = false;
        _error = friendlyError(error);
      });
    }
  }

  Future<void> _openLegalDocument(String path) async {
    try {
      final url = await widget.repository.createPrivateFileUrl(
        'travel-assets',
        path,
      );
      if (!await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        throw StateError('Perangkat tidak dapat membuka berkas.');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Berkas tidak dapat dibuka: $error');
    }
  }

  Future<void> _pickLicenseDate({required bool issued}) async {
    final controller = issued ? _issuedAt : _expiresAt;
    final now = DateTime.now();
    var initial = DateTime.tryParse(controller.text.trim()) ?? now;
    if (initial.isBefore(DateTime(2000))) initial = now;
    if (initial.isAfter(DateTime(now.year + 30, 12, 31))) initial = now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 30, 12, 31),
      helpText: issued ? 'Pilih tanggal terbit izin' : 'Pilih akhir masa berlaku izin',
    );
    if (picked == null || !mounted) return;
    setState(() => controller.text = _dateOnly(picked));
  }

  Future<void> _pickLicenseFile() async {
    if (_submittingLicense) return;
    setState(() => _licenseError = null);
    try {
      final picked = await _pickFile(const ['jpg', 'jpeg', 'png', 'pdf']);
      if (picked == null) return;
      validateTravelFile(
        kind: 'legal',
        fileName: picked.name,
        size: picked.bytes.length,
      );
      if (!mounted) return;
      setState(() {
        _licenseFileName = picked.name;
        _licenseBytes = picked.bytes;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _licenseError = friendlyError(error));
    }
  }

  Future<void> _submitLicense() async {
    if (_submittingLicense) return;
    setState(() {
      _submittingLicense = true;
      _licenseError = null;
    });
    try {
      if (widget.travel == null) {
        throw StateError(
          'Simpan profil Travel terlebih dahulu sebelum mengajukan izin.',
        );
      }
      sanitizeTravelLicensePayload({
        'license_type': _licenseType,
        'license_number': _licenseNumber.text,
        'issued_at': _issuedAt.text,
        'expires_at': _expiresAt.text,
      });
      final bytes = _licenseBytes;
      final fileName = _licenseFileName;
      if (bytes == null || fileName == null) {
        throw ArgumentError('Dokumen izin wajib dipilih.');
      }
      validateTravelFile(kind: 'legal', fileName: fileName, size: bytes.length);
      await widget.repository.submitTravelLicense(
        profileId: widget.profileId,
        licenseType: _licenseType,
        licenseNumber: _licenseNumber.text.trim(),
        issuedAt: _issuedAt.text.trim().isEmpty ? null : _issuedAt.text.trim(),
        expiresAt: _expiresAt.text.trim(),
        fileName: fileName,
        bytes: bytes,
      );
      if (!mounted) return;
      setState(() {
        _submittingLicense = false;
        _licenseType = 'PPIU';
        _licenseNumber.clear();
        _issuedAt.clear();
        _expiresAt.clear();
        _licenseFileName = null;
        _licenseBytes = null;
      });
      _notify('Pengajuan izin berhasil dikirim.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submittingLicense = false;
        _licenseError = friendlyError(error);
      });
    }
  }

  Future<void> _deleteLicense(Map<String, dynamic> license) async {
    final id = _text(license['id']).trim();
    if (id.isEmpty || _deletingLicenseId != null) return;
    final type = _text(license['license_type']).trim();
    final number = _text(license['license_number']).trim();
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Hapus pengajuan izin?'),
            content: Text(
              'Hapus pengajuan izin $type $number? Tindakan ini tidak dapat '
              'dibatalkan.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Hapus'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() {
      _deletingLicenseId = id;
      _licenseError = null;
    });
    try {
      await widget.repository.deleteTravelLicense(
        profileId: widget.profileId,
        licenseId: id,
      );
      if (!mounted) return;
      setState(() => _deletingLicenseId = null);
      _notify('Pengajuan izin berhasil dihapus.');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _deletingLicenseId = null;
        _licenseError = friendlyError(error);
      });
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    Key? fieldKey,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) => TextField(
    key: fieldKey,
    controller: controller,
    enabled: !_saving,
    maxLines: maxLines,
    keyboardType: keyboardType,
    decoration: InputDecoration(labelText: label, hintText: hint),
  );

  @override
  Widget build(BuildContext context) {
    final travel = widget.travel;
    final hasTravel = travel != null;
    final statusKey = _text(travel?['verification_status']).trim().isEmpty
        ? 'draft'
        : _text(travel?['verification_status']).trim();
    final statusLabel =
        travelProfileStatusLabels[statusKey] ??
        travelProfileStatusLabels['draft']!;
    final canSubmitVerification =
        hasTravel && (statusKey == 'draft' || statusKey == 'rejected');
    final rejectionReason = _text(travel?['rejection_reason']).trim();
    final logoPath = _text(travel?['logo_path']).trim();
    final logoUrl = logoPath.isEmpty
        ? null
        : widget.repository.travelLogoUrl(logoPath);
    final legalPath = _text(travel?['legal_doc_path']).trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _TravelNote(
          message:
              'Pengelolaan profil Travel juga dapat diakses melalui portal '
              'web SAFAR.',
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.border),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Status Verifikasi Travel',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.secondaryInk,
                ),
              ),
              _TravelStatusPill(
                label: statusLabel,
                tone: _profileTone(statusKey),
              ),
            ],
          ),
        ),
        if (!hasTravel) ...[
          const SizedBox(height: 10),
          const _TravelInfoBanner(
            message:
                'Profil biro perjalanan Anda belum dibuat. Lengkapi formulir '
                'di bawah ini lalu klik Simpan Profil untuk memulai.',
          ),
        ],
        if (statusKey == 'rejected' && rejectionReason.isNotEmpty) ...[
          const SizedBox(height: 10),
          _TravelDangerBanner(
            title: 'Alasan Penolakan dari Verifikator Kemenhaj/Kemenag:',
            message: rejectionReason,
          ),
        ],
        if (statusKey == 'suspended') ...[
          const SizedBox(height: 10),
          const _TravelDangerBanner(
            message:
                'Akun Travel Anda sedang dalam status Suspended. Hubungi '
                'verifikator Kemenhaj/Kemenag melalui Platform Admin SAFAR '
                'untuk informasi pemulihan.',
          ),
        ],
        const SizedBox(height: 16),
        const _TravelSectionTitle('Informasi Biro Perjalanan'),
        _field(
          _name,
          'Nama Biro Perjalanan *',
          fieldKey: const Key('travel-name-field'),
          hint: 'Contoh: PT Safar Berkah Wisata',
        ),
        const SizedBox(height: 10),
        _field(
          _slug,
          'Slug URL Publik',
          fieldKey: const Key('travel-slug-field'),
          hint: 'contoh: safar-berkah-wisata',
        ),
        const SizedBox(height: 10),
        _field(
          _ppiu,
          'Nomor Izin PPIU',
          fieldKey: const Key('travel-ppiu-field'),
          hint: 'Contoh: U.123 Tahun 2025',
        ),
        const SizedBox(height: 10),
        _field(
          _pihk,
          'Nomor Izin PIHK (Opsional)',
          fieldKey: const Key('travel-pihk-field'),
          hint: 'Contoh: HK.456 Tahun 2025',
        ),
        const SizedBox(height: 10),
        _field(
          _phone,
          'Nomor Telepon / WhatsApp *',
          fieldKey: const Key('travel-phone-field'),
          hint: '0812xxxxxxxx',
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 10),
        _field(
          _email,
          'Email Resmi Biro',
          fieldKey: const Key('travel-email-field'),
          hint: 'info@birotravel.id',
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 10),
        _field(
          _address,
          'Alamat Kantor Pusat *',
          fieldKey: const Key('travel-address-field'),
          hint: 'Alamat lengkap kantor operasional biro perjalanan',
          maxLines: 2,
        ),
        const SizedBox(height: 10),
        _field(
          _description,
          'Deskripsi Biro Perjalanan',
          fieldKey: const Key('travel-desc-field'),
          hint: 'Profil singkat, keunggulan layanan, dan pengalaman bimbingan ibadah...',
          maxLines: 3,
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 12),
          _TravelErrorBox(message: error, boxKey: const Key('travel-profile-error')),
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const Key('travel-save-profile'),
          onPressed: _saving ? null : _saveProfile,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined, size: 18),
          label: Text(_saving ? 'Menyimpan...' : 'Simpan Profil'),
        ),
        if (canSubmitVerification) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('travel-submit-verification'),
            onPressed: _submittingVerify || _saving
                ? null
                : _submitVerification,
            icon: _submittingVerify
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send_outlined, size: 18),
            label: Text(
              _submittingVerify ? 'Mengajukan...' : 'Ajukan Verifikasi',
            ),
          ),
        ],
        const SizedBox(height: 22),
        const _TravelSectionTitle('Logo Biro Perjalanan'),
        const Text(
          'Format JPG, PNG, atau WebP (maks. 2 MB). Ditampilkan pada direktori '
          'publik Travel SAFAR.',
          style: TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.45),
        ),
        if (logoUrl != null) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                logoUrl,
                key: const Key('travel-logo-preview'),
                width: 96,
                height: 96,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  width: 96,
                  height: 96,
                  color: AppTheme.canvas,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.image_outlined,
                    color: AppTheme.muted,
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('travel-upload-logo'),
          onPressed: !hasTravel || _uploadingLogo ? null : _uploadLogo,
          icon: const Icon(Icons.upload_outlined, size: 18),
          label: Text(_uploadingLogo ? 'Mengunggah...' : 'Unggah Logo'),
        ),
        const SizedBox(height: 20),
        const _TravelSectionTitle('Dokumen Legalitas (PPIU/PIHK)'),
        const Text(
          'Format JPG, PNG, atau PDF (maks. 5 MB). Disimpan privat dan hanya '
          'dapat ditinjau oleh Anda serta verifikator Kemenhaj/Kemenag.',
          style: TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.45),
        ),
        if (legalPath.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.canvas,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.description_outlined,
                  size: 18,
                  color: AppTheme.green,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Dokumen Legalitas Terunggah',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('travel-view-legal'),
                  onPressed: () => _openLegalDocument(legalPath),
                  child: const Text('Lihat'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('travel-upload-legal'),
          onPressed: !hasTravel || _uploadingLegal ? null : _uploadLegal,
          icon: const Icon(Icons.upload_file_outlined, size: 18),
          label: Text(
            _uploadingLegal ? 'Mengunggah...' : 'Unggah Dokumen Legalitas',
          ),
        ),
        if (!hasTravel) ...[
          const SizedBox(height: 6),
          const Text(
            'Simpan profil Travel terlebih dahulu untuk mengunggah logo dan '
            'dokumen legalitas.',
            style: TextStyle(color: AppTheme.muted, fontSize: 11.5, height: 1.4),
          ),
        ],
        const SizedBox(height: 22),
        const _TravelSectionTitle('Izin PPIU & PIHK (Verifikasi Kemenhaj/Kemenag)'),
        const Text(
          'PPIU untuk paket umrah, PIHK untuk haji khusus. Izin yang diajukan '
          'akan ditinjau oleh verifikator Kemenhaj/Kemenag sebelum Travel '
          'tampil di marketplace publik.',
          style: TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.45),
        ),
        if (_licenseError case final licenseError?) ...[
          const SizedBox(height: 10),
          _TravelErrorBox(
            message: licenseError,
            boxKey: const Key('travel-license-error'),
          ),
        ],
        const SizedBox(height: 12),
        if (widget.licenses.isEmpty)
          const Text(
            'Belum ada izin yang diajukan.',
            style: TextStyle(color: AppTheme.muted, fontSize: 12.5),
          )
        else
          ...widget.licenses.map(_licenseCard),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const Key('license-type-field'),
          initialValue: _licenseType,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Jenis Izin *'),
          items: const [
            DropdownMenuItem(value: 'PPIU', child: Text('PPIU (Umrah)')),
            DropdownMenuItem(value: 'PIHK', child: Text('PIHK (Haji Khusus)')),
          ],
          onChanged: _submittingLicense
              ? null
              : (value) => setState(() => _licenseType = value ?? 'PPIU'),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('license-number-field'),
          controller: _licenseNumber,
          enabled: !_submittingLicense,
          decoration: const InputDecoration(
            labelText: 'Nomor Izin *',
            hintText: 'Contoh: U.123 Tahun 2026',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('license-issued-field'),
          controller: _issuedAt,
          enabled: !_submittingLicense,
          decoration: InputDecoration(
            labelText: 'Tanggal Terbit',
            hintText: 'YYYY-MM-DD',
            suffixIcon: IconButton(
              tooltip: 'Pilih tanggal terbit',
              onPressed: _submittingLicense
                  ? null
                  : () => _pickLicenseDate(issued: true),
              icon: const Icon(Icons.calendar_today_outlined, size: 18),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('license-expires-field'),
          controller: _expiresAt,
          enabled: !_submittingLicense,
          decoration: InputDecoration(
            labelText: 'Berlaku Sampai *',
            hintText: 'YYYY-MM-DD',
            suffixIcon: IconButton(
              tooltip: 'Pilih tanggal berlaku sampai',
              onPressed: _submittingLicense
                  ? null
                  : () => _pickLicenseDate(issued: false),
              icon: const Icon(Icons.event_outlined, size: 18),
            ),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('license-pick-file'),
          onPressed: _submittingLicense ? null : _pickLicenseFile,
          icon: const Icon(Icons.attach_file_rounded, size: 18),
          label: Text(
            _licenseFileName == null
                ? 'Pilih Dokumen Izin (JPG, PNG, PDF, maks. 5 MB)'
                : 'Dipilih: $_licenseFileName',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('license-submit-button'),
          onPressed: !hasTravel || _submittingLicense ? null : _submitLicense,
          icon: const Icon(Icons.send_outlined, size: 18),
          label: Text(
            _submittingLicense
                ? 'Mengirim...'
                : 'Ajukan Izin untuk Diverifikasi',
          ),
        ),
        if (!hasTravel) ...[
          const SizedBox(height: 6),
          const Text(
            'Simpan profil Travel terlebih dahulu sebelum mengajukan izin.',
            style: TextStyle(color: AppTheme.muted, fontSize: 11.5, height: 1.4),
          ),
        ],
      ],
    );
  }

  Widget _licenseCard(Map<String, dynamic> license) {
    final id = _text(license['id']).trim();
    final status = _text(license['status']).trim();
    final label =
        travelLicenseStatusLabels[status] ??
        (status.isEmpty ? 'Belum tersedia' : status);
    final type = _text(license['license_type']).trim().isEmpty
        ? '-'
        : _text(license['license_type']).trim();
    final number = _text(license['license_number']).trim().isEmpty
        ? '-'
        : _text(license['license_number']).trim();
    final rejection = _text(license['rejection_reason']).trim();
    final canDelete = const ['pending', 'rejected', 'expired'].contains(status);
    final deleting = _deletingLicenseId == id && id.isNotEmpty;
    return Container(
      key: ValueKey('travel-license-$id'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$type · $number',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Terbit ${_fmtDate(license['issued_at'])} · Berlaku s.d. '
                      '${_fmtDate(license['expires_at'])}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _TravelStatusPill(label: label, tone: _licenseTone(status)),
            ],
          ),
          if (rejection.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Alasan penolakan: $rejection',
              style: const TextStyle(
                color: AppTheme.danger,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ],
          if (canDelete) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: ValueKey('delete-license-$id'),
                onPressed: _deletingLicenseId != null || id.isEmpty
                    ? null
                    : () => _deleteLicense(license),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(deleting ? 'Menghapus...' : 'Hapus'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TravelNote extends StatelessWidget {
  const _TravelNote({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppTheme.canvas,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppTheme.border),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, size: 16, color: AppTheme.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: AppTheme.secondaryInk,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}

class _TravelInfoBanner extends StatelessWidget {
  const _TravelInfoBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppTheme.statusPendingSurface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppTheme.statusPendingBorder),
    ),
    child: Text(
      message,
      style: const TextStyle(
        color: AppTheme.statusPendingText,
        fontSize: 12,
        height: 1.45,
      ),
    ),
  );
}

class _TravelDangerBanner extends StatelessWidget {
  const _TravelDangerBanner({this.title, required this.message});

  final String? title;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppTheme.statusRejectedSurface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppTheme.statusRejectedBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Text(
            title!,
            style: const TextStyle(
              color: AppTheme.statusRejectedText,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
        ],
        Text(
          message,
          style: const TextStyle(
            color: AppTheme.statusRejectedText,
            fontSize: 12,
            height: 1.45,
          ),
        ),
      ],
    ),
  );
}

class _TravelErrorBox extends StatelessWidget {
  const _TravelErrorBox({required this.message, this.boxKey});

  final String message;
  final Key? boxKey;

  @override
  Widget build(BuildContext context) => Container(
    key: boxKey,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppTheme.statusRejectedSurface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppTheme.statusRejectedBorder),
    ),
    child: Text(
      message,
      style: const TextStyle(
        color: AppTheme.statusRejectedText,
        fontSize: 12,
        height: 1.4,
      ),
    ),
  );
}

class _TravelSectionTitle extends StatelessWidget {
  const _TravelSectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 16,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
                color: AppTheme.ink,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TravelStatusPill extends StatelessWidget {
  const _TravelStatusPill({required this.label, required this.tone});

  final String label;
  final String tone;

  @override
  Widget build(BuildContext context) {
    final (surface, text, border) = switch (tone) {
      'verified' => (
        AppTheme.statusVerifiedSurface,
        AppTheme.statusVerifiedText,
        AppTheme.statusVerifiedBorder,
      ),
      'pending' => (
        AppTheme.statusPendingSurface,
        AppTheme.statusPendingText,
        AppTheme.statusPendingBorder,
      ),
      'rejected' => (
        AppTheme.statusRejectedSurface,
        AppTheme.statusRejectedText,
        AppTheme.statusRejectedBorder,
      ),
      _ => (
        AppTheme.statusNeutralSurface,
        AppTheme.statusNeutralText,
        AppTheme.statusNeutralBorder,
      ),
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: text, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: text,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
