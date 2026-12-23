class InputValidation {
  static const requiredDocuments = [
    'ktp',
    'kk',
    'passport',
    'foto',
    'buku-nikah',
    'kesehatan',
  ];

  static String? email(String value) {
    final clean = value.trim();
    if (clean.isEmpty) return 'Alamat email wajib diisi.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(clean)) {
      return 'Format alamat email tidak valid.';
    }
    return null;
  }

  static String? password(String value) =>
      value.isEmpty ? 'Kata sandi wajib diisi.' : null;

  static String? fullName(String value) {
    final clean = value.trim();
    if (clean.isEmpty) return 'Nama lengkap wajib diisi.';
    if (clean.length < 2) return 'Nama lengkap minimal 2 karakter.';
    return null;
  }

  static String? phoneNumber(String value) {
    final raw = value.trim();
    if (raw.isEmpty) return 'Nomor telepon / WhatsApp wajib diisi.';
    final clean = raw.replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^[0-9+]{9,16}$').hasMatch(clean)) {
      return 'Format nomor telepon tidak valid. Masukkan 9 hingga 16 digit angka.';
    }
    return null;
  }

  static String? nik(String value) {
    if (!RegExp(r'^[0-9]{16}$').hasMatch(value.trim())) {
      return 'NIK harus 16 digit angka.';
    }
    return null;
  }

  static String? gender(String? value) {
    if (value != 'Laki-laki' && value != 'Perempuan') {
      return 'Jenis kelamin harus dipilih antara "Laki-laki" atau "Perempuan".';
    }
    return null;
  }

  static String? birthDate(
    String value, {
    bool required = false,
    bool mustBeBeforeToday = false,
    DateTime? today,
  }) {
    final clean = value.trim();
    if (clean.isEmpty) {
      return required ? 'Tanggal lahir wajib diisi.' : null;
    }
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(clean)) {
      return 'Format tanggal lahir tidak valid (YYYY-MM-DD).';
    }
    final parsed = DateTime.tryParse(clean);
    if (parsed == null ||
        parsed.year != int.parse(clean.substring(0, 4)) ||
        parsed.month != int.parse(clean.substring(5, 7)) ||
        parsed.day != int.parse(clean.substring(8, 10))) {
      return 'Format tanggal lahir tidak valid (YYYY-MM-DD).';
    }
    final now = today ?? DateTime.now();
    final currentDay = DateTime(now.year, now.month, now.day);
    final birth = DateTime(parsed.year, parsed.month, parsed.day);
    if (mustBeBeforeToday) {
      if (!birth.isBefore(currentDay)) {
        return 'Tanggal lahir harus sebelum hari ini.';
      }
    } else if (birth.isAfter(currentDay)) {
      return 'Tanggal lahir tidak boleh di masa depan.';
    }
    return null;
  }

  static String? transferAmount(String value, num remaining) {
    final amount = num.tryParse(value.trim());
    if (amount == null || amount <= 0) {
      return 'Nominal harus lebih besar dari Rp 0.';
    }
    if (amount > remaining) {
      return 'Nominal tidak boleh melebihi sisa tagihan.';
    }
    return null;
  }

  static String? rejectionReason(String value) =>
      value.trim().isEmpty ? 'Alasan penolakan wajib diisi.' : null;

  static bool isUuid(String value) => RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  ).hasMatch(value.trim());

  static int verifiedDocumentPercentage(Iterable<Map<String, dynamic>> docs) {
    final verified = docs
        .where(
          (document) =>
              document['status'] == 'Lengkap' &&
              requiredDocuments.contains(
                document['document_type'] ?? document['tipe'],
              ),
        )
        .map((document) => document['document_type'] ?? document['tipe'])
        .toSet()
        .length;
    return (verified * 100 ~/ requiredDocuments.length).clamp(0, 100);
  }
}
