/// Validasi pembayaran tunai (cash) yang dicatat Travel. Aturan nominal dan
/// eligibilitas termin mengikuti `paymentService.submitCash` dan
/// `validateTermPaymentEligibility` pada web SAFAR.
library;

String formatRupiahNumber(num value) {
  final rounded = value.round();
  final negative = rounded < 0;
  final digits = rounded.abs().toString();
  final formatted = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => '.',
  );
  return negative ? '-$formatted' : formatted;
}

num _number(dynamic value) =>
    value is num ? value : num.tryParse('${value ?? ''}') ?? 0;

/// Validasi tanggal transaksi `YYYY-MM-DD`; kosong berarti hari ini.
String sanitizeCashPaymentDate(String? value, {DateTime? today}) {
  final clean = (value ?? '').trim();
  if (clean.isEmpty) {
    final now = today ?? DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(clean)) {
    throw ArgumentError(
      'Tanggal transaksi tidak valid (format YYYY-MM-DD).',
    );
  }
  final parsed = DateTime.tryParse(clean);
  if (parsed == null ||
      parsed.year != int.parse(clean.substring(0, 4)) ||
      parsed.month != int.parse(clean.substring(5, 7)) ||
      parsed.day != int.parse(clean.substring(8, 10))) {
    throw ArgumentError(
      'Tanggal transaksi tidak valid (format YYYY-MM-DD).',
    );
  }
  return clean;
}

/// Validasi nominal & jenis pembayaran tunai terhadap sisa tagihan jamaah.
String? validateCashPayment({
  required String? paymentType,
  required num amount,
  required num remaining,
}) {
  if (paymentType != 'installment' && paymentType != 'full') {
    return 'Jenis pembayaran tidak valid.';
  }
  if (!amount.isFinite || amount <= 0) {
    return 'Nominal harus lebih besar dari 0 dan maksimal Rp '
        '${formatRupiahNumber(remaining)}.';
  }
  if (remaining <= 0) {
    return 'Jamaah ini sudah Lunas.';
  }
  if (paymentType == 'full' && amount != remaining) {
    return 'Bayar penuh harus sama persis dengan sisa tagihan '
        '(Rp ${formatRupiahNumber(remaining)}).';
  }
  if (amount > remaining) {
    return 'Nominal tidak valid. Sisa tagihan: Rp '
        '${formatRupiahNumber(remaining)}';
  }
  return null;
}

/// Validasi alokasi termin: kepemilikan termin harus jamaah yang sama dan
/// nominal tidak boleh melebihi batas efektif
/// `target_amount - (verified_amount + pending_amount)`.
String? validateTermPaymentEligibility(
  Map<String, dynamic>? term, {
  required String jamaahId,
  required num amount,
}) {
  if (term == null) return 'Jadwal termin cicilan tidak ditemukan.';
  if (term['jamaah_id'] != jamaahId) {
    return 'Termin cicilan tidak sesuai dengan identitas jamaah.';
  }
  final targetRaw = term['target_amount'];
  final target = targetRaw == null
      ? _number(term['amount'])
      : _number(targetRaw);
  final verified = _number(term['verified_amount']);
  final pending = _number(term['pending_amount']);
  var effectiveRemaining = target - (verified + pending);
  if (effectiveRemaining < 0) effectiveRemaining = 0;
  if (amount > effectiveRemaining) {
    return 'Nominal pembayaran (Rp ${formatRupiahNumber(amount)}) melebihi '
        'sisa kuota termin (Sisa kuota tersedia: Rp '
        '${formatRupiahNumber(effectiveRemaining)}).';
  }
  return null;
}

/// Catatan default dan pembersihan catatan pembayaran tunai.
String sanitizeCashNotes(String? notes) {
  final clean = (notes ?? '').trim();
  return clean.isEmpty ? 'Pembayaran tunai di kantor biro' : clean;
}
