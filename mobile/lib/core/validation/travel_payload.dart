/// Validasi & penyaringan payload Profil Travel, izin PPIU/PIHK, berkas
/// legalitas, dan direktori marketplace. Aturan mengikuti
/// `src/services/travelService.js`, `src/services/marketplaceDirectory.js`,
/// dan trigger `validate_travel_license_submission` di Supabase.
library;

const travelProfileBlockedFields = <String>[
  'id',
  'owner_profile_id',
  'verification_status',
  'verified_by',
  'verified_at',
  'rejection_reason',
  'logo_path',
  'legal_doc_path',
  'created_at',
  'updated_at',
];

const travelProfileAllowedFields = <String>[
  'name',
  'slug',
  'ppiu_number',
  'pihk_number',
  'description',
  'address',
  'phone',
  'email',
];

const travelProfileStatusLabels = <String, String>{
  'draft': 'Draft (Belum Diajukan)',
  'pending': 'Menunggu Verifikasi Kemenhaj/Kemenag',
  'verified': 'Terverifikasi Resmi',
  'rejected': 'Pengajuan Ditolak — Perlu Perbaikan',
  'suspended': 'Dinonaktifkan (Suspended)',
};

const travelLicenseStatusLabels = <String, String>{
  'pending': 'Menunggu Verifikasi',
  'verified': 'Terverifikasi',
  'rejected': 'Ditolak',
  'expired': 'Kedaluwarsa',
  'suspended': 'Ditangguhkan',
};

String _text(dynamic value) => value == null ? '' : '$value';

/// Menormalkan slug publik: huruf kecil, hanya `a-z0-9-`, tanpa `-` di ujung.
/// Mengembalikan string kosong bila tidak ada karakter yang tersisa.
String normalizeTravelSlug(String value) {
  var slug = value.trim().toLowerCase();
  slug = slug.replaceAll(RegExp(r'[^a-z0-9-]+'), '-');
  slug = slug.replaceAll(RegExp(r'^-+|-+$'), '');
  return slug;
}

/// Slug default untuk profil Travel baru: `<nama>-<timestamp base36>`.
String defaultTravelSlug(String name, {required int timestampMs}) {
  final base = name
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return '${base.isEmpty ? 'travel' : base}-${timestampMs.toRadixString(36)}';
}

/// Menyaring payload profil Travel memakai allowlist yang sama dengan
/// `sanitizeTravelProfilePayload` web. Field kepemilikan, status verifikasi,
/// metadata verifikator, dan path storage tidak pernah dikirim dari client.
Map<String, dynamic> sanitizeTravelProfilePayload(
  Map<String, dynamic> input,
) {
  final clean = <String, dynamic>{};

  if (input.containsKey('name')) {
    clean['name'] = _text(input['name']).trim();
  }
  if (input.containsKey('slug')) {
    final slug = normalizeTravelSlug(_text(input['slug']));
    clean['slug'] = slug.isEmpty ? null : slug;
  }
  for (final key in const [
    'ppiu_number',
    'pihk_number',
    'description',
    'address',
    'phone',
  ]) {
    if (!input.containsKey(key)) continue;
    final value = _text(input[key]).trim();
    clean[key] = value.isEmpty ? null : value;
  }
  if (input.containsKey('email')) {
    final value = _text(input['email']).trim().toLowerCase();
    clean['email'] = value.isEmpty ? null : value;
  }

  for (final key in travelProfileBlockedFields) {
    clean.remove(key);
  }
  return clean;
}

/// Validasi nama biro sesuai `createMyTravel`/`updateMyTravel` web:
/// wajib ada dan minimal 2 karakter (pada create, atau saat field dikirim).
String? validateTravelProfileName({
  required bool isCreate,
  String? name,
}) {
  if (!isCreate && name == null) return null;
  if ((name ?? '').trim().length < 2) {
    return 'Nama biro perjalanan wajib diisi minimal 2 karakter.';
  }
  return null;
}

/// Validasi berkas logo/legalitas seperti `validateTravelFile` web.
/// [kind] bernilai `logo` atau `legal`.
void validateTravelFile({
  required String kind,
  required String fileName,
  required int size,
}) {
  final extension = fileName.contains('.')
      ? fileName.split('.').last.toLowerCase()
      : '';
  if (kind == 'logo') {
    if (!const ['jpg', 'jpeg', 'png', 'webp'].contains(extension)) {
      throw ArgumentError('Logo harus berformat JPG, PNG, atau WebP.');
    }
    if (size <= 0) {
      throw ArgumentError('Berkas logo kosong atau tidak dapat dibaca.');
    }
    if (size > 2 * 1024 * 1024) {
      throw ArgumentError('Ukuran logo maksimal 2 MB.');
    }
    return;
  }
  if (kind == 'legal') {
    if (!const ['jpg', 'jpeg', 'png', 'pdf'].contains(extension)) {
      throw ArgumentError(
        'Dokumen legalitas harus berformat JPG, PNG, atau PDF.',
      );
    }
    if (size <= 0) {
      throw ArgumentError('Berkas legalitas kosong atau tidak dapat dibaca.');
    }
    if (size > 5 * 1024 * 1024) {
      throw ArgumentError(
        'Ukuran dokumen legalitas maksimal 5 MB.',
      );
    }
    return;
  }
  throw ArgumentError('Jenis berkas Travel tidak dikenali.');
}

DateTime? _parseDateOnly(String value) {
  final clean = value.trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(clean)) return null;
  final parsed = DateTime.tryParse(clean);
  if (parsed == null ||
      parsed.year != int.parse(clean.substring(0, 4)) ||
      parsed.month != int.parse(clean.substring(5, 7)) ||
      parsed.day != int.parse(clean.substring(8, 10))) {
    return null;
  }
  return DateTime(parsed.year, parsed.month, parsed.day);
}

/// Menyaring & memvalidasi pengajuan izin PPIU/PIHK sesuai
/// `travelService.submitLicense` dan trigger database.
Map<String, dynamic> sanitizeTravelLicensePayload(
  Map<String, dynamic> input, {
  DateTime? today,
}) {
  final licenseType = _text(input['license_type'] ?? input['licenseType'])
      .trim()
      .toUpperCase();
  if (!const ['PPIU', 'PIHK'].contains(licenseType)) {
    throw ArgumentError('Jenis izin harus PPIU atau PIHK.');
  }

  final licenseNumber = _text(
    input['license_number'] ?? input['licenseNumber'],
  ).trim();
  if (licenseNumber.isEmpty) {
    throw ArgumentError('Nomor izin wajib diisi.');
  }

  final expiresRaw = _text(input['expires_at'] ?? input['expiresAt']).trim();
  if (expiresRaw.isEmpty) {
    throw ArgumentError('Tanggal berlaku sampai wajib diisi.');
  }
  final expires = _parseDateOnly(expiresRaw);
  if (expires == null) {
    throw ArgumentError(
      'Tanggal berlaku sampai tidak valid (format YYYY-MM-DD).',
    );
  }

  final issuedRaw = _text(input['issued_at'] ?? input['issuedAt']).trim();
  DateTime? issued;
  if (issuedRaw.isNotEmpty) {
    issued = _parseDateOnly(issuedRaw);
    if (issued == null) {
      throw ArgumentError(
        'Tanggal terbit tidak valid (format YYYY-MM-DD).',
      );
    }
    if (!expires.isAfter(issued)) {
      throw ArgumentError(
        'Tanggal berlaku sampai harus setelah tanggal terbit.',
      );
    }
  }

  final now = today ?? DateTime.now();
  final currentDay = DateTime(now.year, now.month, now.day);
  if (!expires.isAfter(currentDay)) {
    throw ArgumentError('Tanggal kedaluwarsa izin harus setelah hari ini.');
  }

  return {
    'license_type': licenseType,
    'license_number': licenseNumber,
    'issued_at': issued?.toIso8601String().substring(0, 10),
    'expires_at': expires.toIso8601String().substring(0, 10),
  };
}

/// Izin hanya boleh dihapus saat masih menunggu, ditolak, atau kedaluwarsa.
String? validateDeleteTravelLicense(String? status) {
  if (!const ['pending', 'rejected', 'expired'].contains(status)) {
    return 'Izin yang sudah terverifikasi tidak dapat dihapus.';
  }
  return null;
}

/// Pencarian direktori Travel publik: case-insensitive pada nama, deskripsi,
/// alamat, nomor PPIU, dan nomor PIHK (sama dengan web).
List<Map<String, dynamic>> filterPublicTravels(
  List<Map<String, dynamic>> travels,
  String search,
) {
  final query = search.trim().toLowerCase();
  if (query.isEmpty) return List<Map<String, dynamic>>.from(travels);
  return travels.where((travel) {
    return [
      travel['name'],
      travel['description'],
      travel['address'],
      travel['ppiu_number'],
      travel['pihk_number'],
    ].any((value) => _text(value).toLowerCase().contains(query));
  }).toList();
}

/// Paket milik Travel tertentu untuk halaman detail marketplace.
List<Map<String, dynamic>> packagesForTravel(
  List<Map<String, dynamic>> packages,
  String travelId,
) {
  if (travelId.isEmpty) return const [];
  return packages
      .where((package) => package['travel_id'] == travelId)
      .toList();
}
