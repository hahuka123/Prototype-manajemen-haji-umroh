import 'input_validation.dart';

const travelVerificationStatuses = [
  'draft',
  'pending',
  'verified',
  'rejected',
  'suspended',
];

const jamaahStatuses = [
  'Pendaftaran',
  'Dokumen Diproses',
  'Perlu Perbaikan',
  'Dokumen Terverifikasi',
  'Belum Lunas',
  'Siap Berangkat',
  'Sudah Berangkat',
  'Selesai',
];

const packageTypeSuggestions = [
  'Umrah Reguler',
  'Umrah Ramadhan',
  'Umrah Plus',
  'Haji Khusus',
];

String _text(dynamic value) => value == null ? '' : '$value';

String? _validateDateOnly(String value, String label) {
  final clean = value.trim();
  if (clean.isEmpty) return '$label wajib diisi.';
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(clean)) {
    return '$label tidak valid (format YYYY-MM-DD).';
  }
  final parsed = DateTime.tryParse(clean);
  if (parsed == null ||
      parsed.year != int.parse(clean.substring(0, 4)) ||
      parsed.month != int.parse(clean.substring(5, 7)) ||
      parsed.day != int.parse(clean.substring(8, 10))) {
    return '$label tidak valid (format YYYY-MM-DD).';
  }
  return null;
}

DateTime? _parsedDate(String value) =>
    _validateDateOnly(value, 'Tanggal') == null ? DateTime.parse(value) : null;

/// Menyaring payload paket Travel memakai allowlist yang sama dengan
/// `sanitizePackageUpdatePayload` pada web, ditambah validasi form web
/// (`Paket.jsx`). `travel_id`, `id`, `slug`, dan `moderation_status` tidak
/// pernah dikirim dari client.
Map<String, dynamic> sanitizePackagePayload(
  Map<String, dynamic> input, {
  bool isCreate = false,
  int registeredCount = 0,
}) {
  final name = _text(input['name']).trim();
  if (name.isEmpty) {
    throw ArgumentError('Nama paket tidak boleh kosong.');
  }

  final type = _text(input['type']).trim();
  if (type.isEmpty) {
    throw ArgumentError('Jenis paket wajib diisi.');
  }

  final price = num.tryParse(_text(input['price']).trim());
  if (price == null || !price.isFinite || price <= 0) {
    throw ArgumentError('Harga paket harus berupa angka lebih besar dari 0.');
  }

  final departure = _text(input['departure_date']).trim();
  final returnDate = _text(input['return_date']).trim();
  final departureError = _validateDateOnly(
    departure,
    'Tanggal keberangkatan',
  );
  if (departureError != null) throw ArgumentError(departureError);
  final returnError = _validateDateOnly(returnDate, 'Tanggal kepulangan');
  if (returnError != null) throw ArgumentError(returnError);
  if (_parsedDate(returnDate)!.isBefore(_parsedDate(departure)!)) {
    throw ArgumentError(
      'Tanggal kepulangan tidak boleh lebih awal dari tanggal keberangkatan.',
    );
  }

  final duration = int.tryParse(_text(input['duration']).trim());
  if (duration == null || duration <= 0) {
    throw ArgumentError('Durasi hari harus berupa angka lebih besar dari 0.');
  }

  final quotaRaw = _text(input['quota']).trim();
  if (quotaRaw.isEmpty) {
    throw ArgumentError('Kuota jamaah wajib diisi.');
  }
  final quota = int.tryParse(quotaRaw);
  if (quota == null) {
    throw ArgumentError(
      'Kuota jamaah harus berupa bilangan bulat (bukan pecahan atau desimal).',
    );
  }
  if (quota <= 0) {
    throw ArgumentError(
      'Kuota jamaah harus berupa bilangan bulat positif minimal 1 (tidak boleh 0 atau bernilai negatif).',
    );
  }
  if (!isCreate && quota < registeredCount) {
    throw ArgumentError(
      'Kuota baru ($quota) tidak boleh lebih kecil dari jumlah jamaah yang '
      'sudah terdaftar saat ini ($registeredCount jamaah).',
    );
  }

  final description = _text(input['description']).trim();
  final result = <String, dynamic>{
    'name': name,
    'type': type,
    'price': price,
    'departure_date': departure,
    'return_date': returnDate,
    'duration': duration,
    'quota': quota,
    'description': description.isEmpty ? null : description,
    'is_published': isCreate ? false : input['is_published'] == true,
  };

  if (isCreate) {
    // Kolom category NOT NULL di database dan mengikuti pemetaan backfill web:
    // jenis mengandung "haji" -> haji_khusus, selain itu umrah.
    result['category'] = type.toLowerCase().contains('haji')
        ? 'haji_khusus'
        : 'umrah';
  }

  return result;
}

/// Normalisasi waktu jadwal ke format `HH:MM:00` seperti `sanitizeTime` web.
String sanitizeScheduleTime(String value) {
  final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(value.trim());
  if (match == null) return '08:00:00';
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    throw ArgumentError('Waktu jadwal tidak valid (format HH:MM).');
  }
  return '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}:00';
}

/// Menyaring payload jadwal dengan allowlist kolom `schedules` dan
/// memastikan paket yang dipilih milik Travel pengguna.
Map<String, dynamic> sanitizeSchedulePayload(
  Map<String, dynamic> input, {
  required Iterable<String> allowedPackageIds,
}) {
  final packageId = _text(input['package_id']).trim();
  if (packageId.isEmpty) {
    throw ArgumentError('Pilih paket perjalanan terlebih dahulu.');
  }
  if (!allowedPackageIds.contains(packageId)) {
    throw ArgumentError('Paket tidak ditemukan atau bukan milik Travel Anda.');
  }

  final date = _text(input['date']).trim();
  final dateError = _validateDateOnly(date, 'Tanggal pelaksanaan');
  if (dateError != null) throw ArgumentError(dateError);

  final time = sanitizeScheduleTime(_text(input['time']));

  final activity = _text(input['activity']).trim();
  if (activity.isEmpty) {
    throw ArgumentError('Nama kegiatan wajib diisi.');
  }

  final location = _text(input['location']).trim();
  if (location.isEmpty) {
    throw ArgumentError('Lokasi kegiatan wajib diisi.');
  }

  final description = _text(input['description']).trim();
  return {
    'package_id': packageId,
    'date': date,
    'time': time,
    'activity': activity,
    'location': location,
    'description': description.isEmpty ? null : description,
  };
}

/// Menyaring payload pembaruan jamaah oleh Travel. Hanya kolom administratif
/// yang sama dengan `jamaahService.updateJamaah` web yang diizinkan;
/// `profile_id`, `travel_id`, dan `id` tidak pernah dikirim. `package_id`
/// wajib diisi agar trigger tenant tidak melepas jamaah dari Travel.
Map<String, dynamic> sanitizeJamaahManagementPayload(
  Map<String, dynamic> input,
) {
  final nik = _text(input['nik']).trim();
  final nikError = InputValidation.nik(nik);
  if (nikError != null) throw ArgumentError(nikError);

  final gender = _text(input['gender']).trim();
  final genderError = InputValidation.gender(gender);
  if (genderError != null) throw ArgumentError(genderError);

  final phone = _text(input['phone']).trim();
  final phoneError = InputValidation.phoneNumber(phone);
  if (phoneError != null) throw ArgumentError(phoneError);

  final address = _text(input['address']).trim();
  if (address.isEmpty) {
    throw ArgumentError('Alamat jamaah wajib diisi.');
  }

  final birthDate = _text(input['birth_date']).trim();
  final birthError = InputValidation.birthDate(birthDate, required: true);
  if (birthError != null) throw ArgumentError(birthError);

  final packageId = _text(input['package_id']).trim();
  if (packageId.isEmpty) {
    throw ArgumentError('Paket jamaah wajib dipilih.');
  }

  final status = _text(input['status']).trim();
  if (!jamaahStatuses.contains(status)) {
    throw ArgumentError('Status jamaah tidak valid.');
  }

  final passport = _text(input['passport_number']).trim();
  return {
    'nik': nik,
    'passport_number': passport.isEmpty ? null : passport,
    'gender': gender,
    'phone': phone,
    'address': address,
    'birth_date': birthDate,
    'package_id': packageId,
    'status': status,
  };
}

/// Penangguhan Travel hanya boleh untuk status `verified` dan wajib beralasan.
/// Platform Admin tidak pernah dapat menetapkan `verified`/`rejected`.
String? validateSuspendTravel(String? currentStatus, String reason) {
  if (currentStatus != 'verified') {
    return 'Penangguhan hanya diizinkan untuk Travel berstatus verified.';
  }
  if (reason.trim().isEmpty) {
    return 'Alasan penangguhan wajib diisi.';
  }
  return null;
}
