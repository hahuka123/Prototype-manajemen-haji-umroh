import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/error_message.dart';
import '../core/theme/app_theme.dart';
import '../core/validation/input_validation.dart';
import '../data/repositories/safar_repository.dart';

class BookingSheet extends StatefulWidget {
  const BookingSheet({
    required this.packageData,
    required this.profile,
    required this.jamaah,
    required this.repository,
    super.key,
  });

  final Map<String, dynamic> packageData;
  final Map<String, dynamic> profile;
  final Map<String, dynamic>? jamaah;
  final SafarRepository repository;

  @override
  State<BookingSheet> createState() => _BookingSheetState();
}

class _TravelerEntry {
  _TravelerEntry({
    required this.id,
    required this.isPrimary,
    Map<String, dynamic>? jamaah,
    required String fallbackName,
    required String fallbackPhone,
  }) : fullName = TextEditingController(
         text: isPrimary ? fallbackName.trim() : '',
       ),
       nik = TextEditingController(
         text: isPrimary ? _text(jamaah?['nik']) : '',
       ),
       passport = TextEditingController(
         text: isPrimary ? _text(jamaah?['passport_number']) : '',
       ),
       birthDate = TextEditingController(
         text: isPrimary ? _dateText(jamaah?['birth_date']) : '',
       ),
       phone = TextEditingController(
         text: isPrimary
             ? _firstNonEmpty(_text(jamaah?['phone']), fallbackPhone)
             : '',
       ),
       address = TextEditingController(
         text: isPrimary ? _text(jamaah?['address']) : '',
       ),
       relationship = TextEditingController(),
       gender = isPrimary && _text(jamaah?['gender']) == 'Perempuan'
           ? 'Perempuan'
           : 'Laki-laki';

  final int id;
  final bool isPrimary;
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  final TextEditingController fullName;
  final TextEditingController nik;
  final TextEditingController passport;
  final TextEditingController birthDate;
  final TextEditingController phone;
  final TextEditingController address;
  final TextEditingController relationship;
  String gender;

  void dispose() {
    fullName.dispose();
    nik.dispose();
    passport.dispose();
    birthDate.dispose();
    phone.dispose();
    address.dispose();
    relationship.dispose();
  }
}

class _BookingSheetState extends State<BookingSheet> {
  final _notes = TextEditingController();
  final List<_TravelerEntry> _travelers = [];
  var _nextId = 1;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _travelers.add(
      _TravelerEntry(
        id: _nextId++,
        isPrimary: true,
        jamaah: widget.jamaah,
        fallbackName: _text(widget.profile['full_name']),
        fallbackPhone: _text(widget.profile['phone']),
      ),
    );
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final entry in _travelers) {
      entry.dispose();
    }
    super.dispose();
  }

  num get _price => _number(widget.packageData['price']);

  String get _packageName =>
      widget.packageData['name'] as String? ?? 'Paket perjalanan';

  void _addTraveler() {
    if (_travelers.length >= 50) {
      setState(() => _error = 'Booking request maksimal berisi 50 jamaah.');
      return;
    }
    setState(() {
      _error = null;
      _travelers.add(
        _TravelerEntry(
          id: _nextId++,
          isPrimary: false,
          fallbackName: '',
          fallbackPhone: '',
        ),
      );
    });
  }

  void _removeTraveler(int index) {
    if (index == 0) return;
    setState(() {
      final removed = _travelers.removeAt(index);
      removed.dispose();
    });
  }

  Future<void> _pickBirthDate(_TravelerEntry entry) async {
    final now = DateTime.now();
    final lastDate = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: 1));
    var initial = DateTime.tryParse(entry.birthDate.text.trim());
    if (initial == null || initial.isAfter(lastDate)) {
      initial = DateTime(1995, 1, 1);
    }
    if (initial.isBefore(DateTime(1900, 1, 1))) {
      initial = DateTime(1900, 1, 1);
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900, 1, 1),
      lastDate: lastDate,
      helpText: 'Pilih tanggal lahir',
    );
    if (picked == null) return;
    entry.birthDate.text =
        '${picked.year.toString().padLeft(4, '0')}-'
        '${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _error = null);
    var valid = true;
    for (final entry in _travelers) {
      if (!(entry.formKey.currentState?.validate() ?? false)) {
        valid = false;
      }
    }
    if (!valid) {
      setState(() => _error = 'Periksa kembali data jamaah yang ditandai.');
      return;
    }

    final travelers = _travelers
        .map(
          (entry) => <String, dynamic>{
            'full_name': entry.fullName.text,
            'nik': entry.nik.text,
            'passport_number': entry.passport.text,
            'birth_date': entry.birthDate.text,
            'gender': entry.gender,
            'phone': entry.phone.text,
            'address': entry.address.text,
            'relationship': entry.isPrimary ? '' : entry.relationship.text,
            'is_primary': entry.isPrimary,
          },
        )
        .toList();

    setState(() => _saving = true);
    try {
      final result = await widget.repository.createBookingRequest(
        packageId: _text(widget.packageData['id']),
        travelers: travelers,
        customerNotes: _notes.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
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
        height: height * 0.9,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ajukan booking paket',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _packageName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.muted,
                          ),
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
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PackageSummary(
                      packageData: widget.packageData,
                      travelerCount: _travelers.length,
                    ),
                    const SizedBox(height: 12),
                    const _NoticeBox(
                      message:
                          'Booking request belum mengunci kursi. Travel akan '
                          'meninjau data jamaah lalu memberi respons melalui '
                          'aplikasi.',
                    ),
                    const SizedBox(height: 14),
                    for (var index = 0; index < _travelers.length; index++) ...[
                      _buildTravelerCard(index, _travelers[index]),
                      const SizedBox(height: 12),
                    ],
                    OutlinedButton.icon(
                      onPressed: _saving ? null : _addTraveler,
                      icon: const Icon(Icons.person_add_alt_1_outlined),
                      label: Text('Tambah jamaah (${_travelers.length}/50)'),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _notes,
                      enabled: !_saving,
                      maxLines: 2,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Catatan untuk Travel (opsional)',
                        hintText: 'Contoh: permintaan kamar atau jadwal khusus',
                      ),
                    ),
                    if (_error case final errorMessage?) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorMessage,
                        style: const TextStyle(
                          color: AppTheme.danger,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Estimasi total',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppTheme.muted,
                            ),
                          ),
                          Text(
                            _rupiah(_price * _travelers.length),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _saving ? null : _submit,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
                      label: Text(_saving ? 'Mengirim...' : 'Kirim booking'),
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

  Widget _buildTravelerCard(int index, _TravelerEntry entry) {
    final title = entry.isPrimary
        ? 'Jamaah utama'
        : 'Jamaah tambahan ${index + 1}';
    return Card(
      key: ValueKey(entry.id),
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
        child: Form(
          key: entry.formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  if (!entry.isPrimary)
                    TextButton(
                      onPressed: _saving ? null : () => _removeTraveler(index),
                      child: const Text('Hapus'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: entry.fullName,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nama lengkap (sesuai KTP) *',
                ),
                validator: (value) => InputValidation.fullName(value ?? ''),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: entry.nik,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                maxLength: 16,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'NIK (16 digit) *',
                  counterText: '',
                ),
                validator: (value) => InputValidation.nik(value ?? ''),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: entry.passport,
                enabled: !_saving,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Nomor paspor (opsional)',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: entry.birthDate,
                readOnly: true,
                enabled: !_saving,
                onTap: _saving ? null : () => _pickBirthDate(entry),
                decoration: const InputDecoration(
                  labelText: 'Tanggal lahir *',
                  hintText: 'Pilih tanggal',
                  suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                ),
                validator: (value) => InputValidation.birthDate(
                  value ?? '',
                  required: true,
                  mustBeBeforeToday: true,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: entry.gender,
                decoration: const InputDecoration(labelText: 'Jenis kelamin *'),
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
                    : (value) =>
                          setState(() => entry.gender = value ?? 'Laki-laki'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: entry.phone,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: entry.isPrimary
                      ? 'Nomor telepon / WhatsApp *'
                      : 'Nomor telepon / WhatsApp (opsional)',
                ),
                validator: (value) {
                  final clean = (value ?? '').trim();
                  if (!entry.isPrimary && clean.isEmpty) return null;
                  return InputValidation.phoneNumber(clean);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: entry.address,
                enabled: !_saving,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: entry.isPrimary
                      ? 'Alamat domisili lengkap *'
                      : 'Alamat domisili (opsional)',
                ),
                validator: (value) {
                  if (!entry.isPrimary) return null;
                  if ((value ?? '').trim().isEmpty) {
                    return 'Alamat lengkap domisili wajib diisi.';
                  }
                  return null;
                },
              ),
              if (!entry.isPrimary) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: entry.relationship,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'Hubungan dengan jamaah utama (opsional)',
                    hintText: 'Contoh: Istri, Anak, Orang Tua',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PackageSummary extends StatelessWidget {
  const _PackageSummary({
    required this.packageData,
    required this.travelerCount,
  });

  final Map<String, dynamic> packageData;
  final int travelerCount;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final price = _number(packageData['price']);
    final travelName = packageData['travel_name'] as String? ?? 'Travel SAFAR';
    final departure = packageData['departure_date'];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            packageData['name'] as String? ?? 'Paket perjalanan',
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$travelName · ${_rupiah(price)} / jamaah',
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          if (departure != null) ...[
            const SizedBox(height: 4),
            Text(
              'Berangkat ${_date(departure)} · $travelerCount jamaah',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.secondaryInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox({required this.message});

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

num _number(dynamic value) =>
    value is num ? value : num.tryParse('${value ?? 0}') ?? 0;

String _rupiah(dynamic value) {
  final number = _number(value).round();
  final formatted = number.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => '.',
  );
  return 'Rp $formatted';
}

String _date(dynamic value) {
  final parsed = DateTime.tryParse('${value ?? ''}');
  if (parsed == null) return '${value ?? '-'}';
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
