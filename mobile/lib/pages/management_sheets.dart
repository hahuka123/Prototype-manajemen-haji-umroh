import 'package:material_ui/material_ui.dart';

import '../core/error_message.dart';
import '../core/theme/app_theme.dart';
import '../core/validation/management_payload.dart';
import '../data/repositories/safar_repository.dart';

String _text(dynamic value) => value == null ? '' : '$value';

String _dateOnly(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

String _dateText(dynamic value) {
  final parsed = DateTime.tryParse(_text(value));
  return parsed == null ? '' : _dateOnly(parsed);
}

String _numberText(dynamic value) {
  if (value == null) return '';
  if (value is num && value == value.roundToDouble()) {
    return value.toInt().toString();
  }
  return '$value';
}

class PackageEditorSheet extends StatefulWidget {
  const PackageEditorSheet({
    required this.repository,
    required this.profileId,
    this.packageData,
    super.key,
  });

  final SafarRepository repository;
  final String profileId;
  final Map<String, dynamic>? packageData;

  @override
  State<PackageEditorSheet> createState() => _PackageEditorSheetState();
}

class _PackageEditorSheetState extends State<PackageEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _type;
  late final TextEditingController _price;
  late final TextEditingController _departure;
  late final TextEditingController _returnDate;
  late final TextEditingController _duration;
  late final TextEditingController _quota;
  late final TextEditingController _description;
  late bool _isPublished;
  bool _saving = false;
  String? _error;

  bool get _isNew => widget.packageData == null;

  @override
  void initState() {
    super.initState();
    final data = widget.packageData ?? const <String, dynamic>{};
    _name = TextEditingController(text: _text(data['name']));
    _type = TextEditingController(
      text: _text(data['type']).isEmpty ? 'Umrah Reguler' : _text(data['type']),
    );
    _price = TextEditingController(text: _numberText(data['price']));
    _departure = TextEditingController(text: _dateText(data['departure_date']));
    _returnDate = TextEditingController(text: _dateText(data['return_date']));
    _duration = TextEditingController(text: _numberText(data['duration']));
    _quota = TextEditingController(text: _numberText(data['quota']));
    _description = TextEditingController(text: _text(data['description']));
    _isPublished = data['is_published'] == true;
  }

  @override
  void dispose() {
    _name.dispose();
    _type.dispose();
    _price.dispose();
    _departure.dispose();
    _returnDate.dispose();
    _duration.dispose();
    _quota.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool departure) async {
    final current = DateTime.tryParse(
      (departure ? _departure.text : _returnDate.text).trim(),
    );
    final now = DateTime.now();
    final first = DateTime(now.year - 1, 1, 1);
    final last = DateTime(now.year + 10, 12, 31);
    var initial = current ?? DateTime(now.year + 1, 1, 1);
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: departure
          ? 'Pilih tanggal keberangkatan'
          : 'Pilih tanggal kepulangan',
    );
    if (picked == null) return;
    setState(() {
      if (departure) {
        _departure.text = _dateOnly(picked);
      } else {
        _returnDate.text = _dateOnly(picked);
      }
      final dep = DateTime.tryParse(_departure.text.trim());
      final ret = DateTime.tryParse(_returnDate.text.trim());
      if (dep != null && ret != null && !ret.isBefore(dep)) {
        _duration.text = '${ret.difference(dep).inDays + 1}';
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final payload = <String, dynamic>{
      'name': _name.text.trim(),
      'type': _type.text.trim(),
      'price': _price.text.trim(),
      'departure_date': _departure.text.trim(),
      'return_date': _returnDate.text.trim(),
      'duration': _duration.text.trim(),
      'quota': _quota.text.trim(),
      'description': _description.text.trim(),
      'is_published': _isNew ? false : _isPublished,
    };
    try {
      sanitizePackagePayload(payload, isCreate: _isNew);
    } catch (error) {
      setState(() => _error = friendlyError(error));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_isNew) {
        await widget.repository.createPackage(
          profileId: widget.profileId,
          payload: payload,
        );
        if (!mounted) return;
        Navigator.pop(
          context,
          'Paket berhasil ditambahkan. Paket baru belum tampil di katalog '
          'publik sampai dimoderasi Platform Admin.',
        );
      } else {
        await widget.repository.updatePackage(
          profileId: widget.profileId,
          packageId: widget.packageData!['id'] as String,
          payload: payload,
        );
        if (!mounted) return;
        Navigator.pop(context, 'Paket berhasil diperbarui.');
      }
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
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: height * 0.9,
        child: Column(
          children: [
            _SheetHeader(
              title: _isNew ? 'Tambah paket' : 'Edit paket',
              subtitle: _isNew
                  ? 'Paket baru akan ditinjau sebelum tampil di katalog publik.'
                  : 'Perbarui informasi paket perjalanan Travel Anda.',
              onClose: _saving ? null : () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _name,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama paket *',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _type,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Jenis paket *',
                        hintText: 'Contoh: Umrah Reguler',
                        helperText:
                            'Jenis mengandung "Haji" dipetakan ke Haji Khusus.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _price,
                      enabled: !_saving,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Harga per jamaah (Rp) *',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _departure,
                      readOnly: true,
                      enabled: !_saving,
                      onTap: _saving ? null : () => _pickDate(true),
                      decoration: const InputDecoration(
                        labelText: 'Tanggal keberangkatan *',
                        hintText: 'Pilih tanggal',
                        suffixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _returnDate,
                      readOnly: true,
                      enabled: !_saving,
                      onTap: _saving ? null : () => _pickDate(false),
                      decoration: const InputDecoration(
                        labelText: 'Tanggal kepulangan *',
                        hintText: 'Pilih tanggal',
                        suffixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _duration,
                            enabled: !_saving,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Durasi (hari) *',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _quota,
                            enabled: !_saving,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Kuota jamaah *',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _description,
                      enabled: !_saving,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Deskripsi (opsional)',
                      ),
                    ),
                    if (!_isNew) ...[
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Dipublikasikan'),
                        subtitle: const Text(
                          'Hanya berlaku bila paket sudah disetujui Platform '
                          'Admin, Travel terverifikasi, dan izin valid.',
                        ),
                        value: _isPublished,
                        onChanged: _saving
                            ? null
                            : (value) =>
                                  setState(() => _isPublished = value),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      const _SheetNotice(
                        message:
                            'Paket baru selalu dibuat belum dipublikasikan. '
                            'Publikasi dan moderasi dilakukan Platform Admin.',
                      ),
                    ],
                    if (_error case final errorMessage?) ...[
                      const SizedBox(height: 12),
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
            _SheetSaveBar(
              saving: _saving,
              label: _saving
                  ? 'Menyimpan...'
                  : _isNew
                  ? 'Simpan paket'
                  : 'Simpan perubahan',
              onSave: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class ScheduleEditorSheet extends StatefulWidget {
  const ScheduleEditorSheet({
    required this.repository,
    required this.profileId,
    required this.packages,
    this.scheduleData,
    super.key,
  });

  final SafarRepository repository;
  final String profileId;
  final List<Map<String, dynamic>> packages;
  final Map<String, dynamic>? scheduleData;

  @override
  State<ScheduleEditorSheet> createState() => _ScheduleEditorSheetState();
}

class _ScheduleEditorSheetState extends State<ScheduleEditorSheet> {
  late final TextEditingController _date;
  late final TextEditingController _time;
  late final TextEditingController _activity;
  late final TextEditingController _location;
  late final TextEditingController _description;
  late String _packageId;
  bool _saving = false;
  String? _error;

  bool get _isNew => widget.scheduleData == null;

  @override
  void initState() {
    super.initState();
    final data = widget.scheduleData ?? const <String, dynamic>{};
    final packageIds = widget.packages
        .map((item) => _text(item['id']))
        .toList();
    final rawPackage = _text(data['package_id']);
    _packageId = packageIds.contains(rawPackage)
        ? rawPackage
        : (packageIds.isEmpty ? '' : packageIds.first);
    _date = TextEditingController(
      text: _dateText(data['date']) == ''
          ? _dateOnly(DateTime.now())
          : _dateText(data['date']),
    );
    final rawTime = _text(data['time']);
    _time = TextEditingController(
      text: rawTime.length >= 5 ? rawTime.substring(0, 5) : '08:00',
    );
    _activity = TextEditingController(text: _text(data['activity']));
    _location = TextEditingController(text: _text(data['location']));
    _description = TextEditingController(text: _text(data['description']));
  }

  @override
  void dispose() {
    _date.dispose();
    _time.dispose();
    _activity.dispose();
    _location.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_date.text.trim()) ??
        DateTime(now.year + 1, 1, 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 10, 12, 31),
      helpText: 'Pilih tanggal kegiatan',
    );
    if (picked == null) return;
    setState(() => _date.text = _dateOnly(picked));
  }

  Future<void> _pickTime() async {
    final parts = _time.text.trim().split(':');
    final initial = TimeOfDay(
      hour: parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 8) : 8,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: 'Pilih waktu kegiatan',
    );
    if (picked == null) return;
    setState(() {
      _time.text =
          '${picked.hour.toString().padLeft(2, '0')}:'
          '${picked.minute.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final payload = <String, dynamic>{
      'package_id': _packageId,
      'date': _date.text.trim(),
      'time': _time.text.trim(),
      'activity': _activity.text.trim(),
      'location': _location.text.trim(),
      'description': _description.text.trim(),
    };
    try {
      sanitizeSchedulePayload(
        payload,
        allowedPackageIds: widget.packages.map((item) => _text(item['id'])),
      );
    } catch (error) {
      setState(() => _error = friendlyError(error));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_isNew) {
        await widget.repository.createSchedule(
          profileId: widget.profileId,
          payload: payload,
        );
      } else {
        await widget.repository.updateSchedule(
          profileId: widget.profileId,
          scheduleId: widget.scheduleData!['id'] as String,
          payload: payload,
        );
      }
      if (!mounted) return;
      Navigator.pop(
        context,
        _isNew ? 'Jadwal kegiatan berhasil ditambahkan.' : 'Jadwal diperbarui.',
      );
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
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: height * 0.9,
        child: Column(
          children: [
            _SheetHeader(
              title: _isNew ? 'Tambah jadwal' : 'Edit jadwal',
              subtitle: 'Agenda kegiatan untuk paket perjalanan Anda.',
              onClose: _saving ? null : () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _packageId,
                      decoration: const InputDecoration(
                        labelText: 'Paket perjalanan *',
                      ),
                      items: widget.packages
                          .map(
                            (item) => DropdownMenuItem(
                              value: _text(item['id']),
                              child: Text(
                                _text(item['name']),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _saving
                          ? null
                          : (value) => setState(
                              () => _packageId = value ?? _packageId,
                            ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _activity,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Nama kegiatan / agenda *',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _date,
                      readOnly: true,
                      enabled: !_saving,
                      onTap: _saving ? null : _pickDate,
                      decoration: const InputDecoration(
                        labelText: 'Tanggal pelaksanaan *',
                        suffixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _time,
                      readOnly: true,
                      enabled: !_saving,
                      onTap: _saving ? null : _pickTime,
                      decoration: const InputDecoration(
                        labelText: 'Waktu (Jam:Menit) *',
                        suffixIcon: Icon(Icons.schedule_outlined, size: 18),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _location,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Lokasi kegiatan *',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _description,
                      enabled: !_saving,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Keterangan / instruksi untuk jamaah',
                      ),
                    ),
                    if (_error case final errorMessage?) ...[
                      const SizedBox(height: 12),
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
            _SheetSaveBar(
              saving: _saving,
              label: _saving
                  ? 'Menyimpan...'
                  : _isNew
                  ? 'Simpan jadwal'
                  : 'Simpan perubahan',
              onSave: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class JamaahManagementSheet extends StatefulWidget {
  const JamaahManagementSheet({
    required this.repository,
    required this.profileId,
    required this.jamaah,
    required this.packages,
    super.key,
  });

  final SafarRepository repository;
  final String profileId;
  final Map<String, dynamic> jamaah;
  final List<Map<String, dynamic>> packages;

  @override
  State<JamaahManagementSheet> createState() => _JamaahManagementSheetState();
}

class _JamaahManagementSheetState extends State<JamaahManagementSheet> {
  late final TextEditingController _nik;
  late final TextEditingController _passport;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _birthDate;
  late String _gender;
  late String _packageId;
  late String _status;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final data = widget.jamaah;
    _nik = TextEditingController(text: _text(data['nik']));
    _passport = TextEditingController(text: _text(data['passport_number']));
    _phone = TextEditingController(text: _text(data['phone']));
    _address = TextEditingController(text: _text(data['address']));
    _birthDate = TextEditingController(text: _dateText(data['birth_date']));
    _gender = _text(data['gender']) == 'Perempuan'
        ? 'Perempuan'
        : 'Laki-laki';
    final packageIds = widget.packages
        .map((item) => _text(item['id']))
        .toList();
    final currentPackage = _text(data['package_id']);
    _packageId = packageIds.contains(currentPackage)
        ? currentPackage
        : (packageIds.isEmpty ? '' : packageIds.first);
    final currentStatus = _text(data['status']);
    _status = jamaahStatuses.contains(currentStatus)
        ? currentStatus
        : jamaahStatuses.first;
  }

  @override
  void dispose() {
    _nik.dispose();
    _passport.dispose();
    _phone.dispose();
    _address.dispose();
    _birthDate.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    var initial = DateTime.tryParse(_birthDate.text.trim()) ??
        DateTime(1995, 1, 1);
    if (initial.isAfter(today)) initial = DateTime(1995, 1, 1);
    if (initial.isBefore(DateTime(1900, 1, 1))) {
      initial = DateTime(1900, 1, 1);
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900, 1, 1),
      lastDate: today,
      helpText: 'Pilih tanggal lahir jamaah',
    );
    if (picked == null) return;
    setState(() => _birthDate.text = _dateOnly(picked));
  }

  Future<void> _save() async {
    if (_saving) return;
    final payload = <String, dynamic>{
      'nik': _nik.text.trim(),
      'passport_number': _passport.text.trim(),
      'gender': _gender,
      'phone': _phone.text.trim(),
      'address': _address.text.trim(),
      'birth_date': _birthDate.text.trim(),
      'package_id': _packageId,
      'status': _status,
    };
    try {
      sanitizeJamaahManagementPayload(payload);
    } catch (error) {
      setState(() => _error = friendlyError(error));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.updateJamaahByTravel(
        profileId: widget.profileId,
        jamaahId: widget.jamaah['id'] as String,
        payload: payload,
      );
      if (!mounted) return;
      Navigator.pop(context, 'Data jamaah berhasil diperbarui.');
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
    final profiles = Map<String, dynamic>.from(
      widget.jamaah['profiles'] as Map? ?? const {},
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: height * 0.9,
        child: Column(
          children: [
            _SheetHeader(
              title: 'Kelola jamaah',
              subtitle: _text(profiles['full_name']).isEmpty
                  ? 'Data administratif jamaah'
                  : _text(profiles['full_name']),
              onClose: _saving ? null : () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _SheetNotice(
                      message:
                          'Travel dapat memperbarui data administratif, paket, '
                          'dan status jamaah. Profil akun jamaah tidak diubah '
                          'dari layar ini.',
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _nik,
                      enabled: !_saving,
                      keyboardType: TextInputType.number,
                      maxLength: 16,
                      decoration: const InputDecoration(
                        labelText: 'NIK (16 digit) *',
                        counterText: '',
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
                    TextFormField(
                      controller: _phone,
                      enabled: !_saving,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Nomor telepon / WhatsApp *',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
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
                          : (value) =>
                                setState(() => _gender = value ?? 'Laki-laki'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _birthDate,
                      readOnly: true,
                      enabled: !_saving,
                      onTap: _saving ? null : _pickBirthDate,
                      decoration: const InputDecoration(
                        labelText: 'Tanggal lahir *',
                        suffixIcon: Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                        ),
                      ),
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
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _packageId,
                      decoration: const InputDecoration(
                        labelText: 'Paket perjalanan *',
                      ),
                      items: widget.packages
                          .map(
                            (item) => DropdownMenuItem(
                              value: _text(item['id']),
                              child: Text(
                                _text(item['name']),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _saving
                          ? null
                          : (value) =>
                                setState(() => _packageId = value ?? _packageId),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _status,
                      decoration: const InputDecoration(
                        labelText: 'Status jamaah *',
                      ),
                      items: jamaahStatuses
                          .map(
                            (status) => DropdownMenuItem(
                              value: status,
                              child: Text(status),
                            ),
                          )
                          .toList(),
                      onChanged: _saving
                          ? null
                          : (value) =>
                                setState(() => _status = value ?? _status),
                    ),
                    if (_error case final errorMessage?) ...[
                      const SizedBox(height: 12),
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
            _SheetSaveBar(
              saving: _saving,
              label: _saving ? 'Menyimpan...' : 'Simpan perubahan',
              onSave: _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 14, 8, 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Tutup',
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );
}

class _SheetNotice extends StatelessWidget {
  const _SheetNotice({required this.message});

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

class _SheetSaveBar extends StatelessWidget {
  const _SheetSaveBar({
    required this.saving,
    required this.label,
    required this.onSave,
  });

  final bool saving;
  final String label;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: saving ? null : onSave,
          icon: saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined, size: 18),
          label: Text(label),
        ),
      ),
    ),
  );
}
