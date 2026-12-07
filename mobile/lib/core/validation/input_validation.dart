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
