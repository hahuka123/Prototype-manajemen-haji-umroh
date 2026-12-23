/// Validasi & pemetaan termin cicilan yang mengikuti
/// `src/services/installmentService.js`, `src/services/paymentService.js`,
/// serta dialog transfer `AjukanPembayaran.jsx` pada web SAFAR.
library;

import 'dart:math' as math;

import 'cash_payment_payload.dart';

String _text(dynamic value) => value == null ? '' : '$value';

num _number(dynamic value) =>
    value is num ? value : num.tryParse('${value ?? ''}') ?? 0;

num? _parseNumber(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.isFinite ? value : null;
  final clean = '$value'.trim();
  if (clean.isEmpty) return 0;
  final parsed = num.tryParse(clean);
  return parsed != null && parsed.isFinite ? parsed : null;
}

String _formatDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

/// Tanggal hari ini menurut zona waktu Asia/Jakarta (WIB) `YYYY-MM-DD`.
String jakartaDateString({DateTime? now}) {
  final jakarta = (now ?? DateTime.now())
      .toUtc()
      .add(const Duration(hours: 7));
  return _formatDate(jakarta);
}

/// Tanggal jatuh tempo bawaan termin baru: 30 hari dari hari ini (WIB).
String defaultInstallmentDueDate({DateTime? now}) {
  final jakarta = (now ?? DateTime.now())
      .toUtc()
      .add(const Duration(hours: 7, days: 30));
  return _formatDate(jakarta);
}

/// Status termin deterministik seperti `calculateTermStatus` di web:
/// `paid` (terverifikasi >= target), `pending` (ada pembayaran menunggu),
/// `overdue` (melewati jatuh tempo), atau `unpaid`.
String calculateTermStatus({
  required num targetAmount,
  num verifiedAmount = 0,
  num pendingAmount = 0,
  String? dueDate,
  String? currentDateStr,
}) {
  final target = _number(targetAmount);
  final verified = _number(verifiedAmount);
  final pending = _number(pendingAmount);
  final today = (currentDateStr ?? jakartaDateString()).trim();

  if (verified >= target && target > 0) return 'paid';
  if (pending > 0) return 'pending';
  final due = (dueDate ?? '').trim();
  if (due.isNotEmpty) {
    final dueDay = due.length >= 10 ? due.substring(0, 10) : due;
    if (today.compareTo(dueDay) > 0) return 'overdue';
  }
  return 'unpaid';
}

/// Daftar pesan kesalahan input termin (kosong berarti valid), sama dengan
/// `validateTermInput` pada web.
List<String> validateTermInput(Map<String, dynamic> payload) {
  final errors = <String>[];
  final termNumber = _parseNumber(payload['term_number']);
  final amount = _parseNumber(payload['amount'] ?? payload['target_amount']);

  if (_text(payload['jamaah_id']).trim().isEmpty) {
    errors.add('ID Jamaah wajib diisi.');
  }
  if (termNumber == null ||
      termNumber <= 0 ||
      termNumber != termNumber.roundToDouble()) {
    errors.add(
      'Nomor urut termin harus berupa bilangan bulat positif (>= 1).',
    );
  }
  if (_text(payload['title']).trim().isEmpty) {
    errors.add('Judul termin cicilan wajib diisi.');
  }
  if (amount == null || amount <= 0) {
    errors.add('Nominal target termin harus lebih besar dari Rp 0.');
  }
  final dueDate = _text(payload['due_date']).trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(dueDate)) {
    errors.add(
      'Tanggal jatuh tempo wajib diisi dengan format YYYY-MM-DD yang valid.',
    );
  }
  return errors;
}

/// Menyaring payload termin ke kolom yang diizinkan web (`jamaah_id`,
/// `term_number`, `title`, `amount`, `due_date`, `notes`) dan melempar
/// [ArgumentError] bila validasi gagal.
Map<String, dynamic> sanitizeInstallmentTermPayload(
  Map<String, dynamic> input,
) {
  final errors = validateTermInput(input);
  if (errors.isNotEmpty) throw ArgumentError(errors.join(' '));
  final notes = _text(input['notes']).trim();
  return <String, dynamic>{
    'jamaah_id': _text(input['jamaah_id']).trim(),
    'term_number': _number(input['term_number']).toInt(),
    'title': _text(input['title']).trim(),
    'amount': _number(input['amount'] ?? input['target_amount']),
    'due_date': _text(input['due_date']).trim().substring(0, 10),
    'notes': notes.isEmpty ? null : notes,
  };
}

/// Sisa kuota efektif termin setelah memperhitungkan pembayaran terverifikasi
/// dan yang masih menunggu verifikasi.
num effectiveTermRemaining(Map<String, dynamic> term) {
  final target = _number(term['target_amount'] ?? term['amount']);
  final verified = _number(term['verified_amount']);
  final pending = _number(term['pending_amount']);
  final value = target - (verified + pending);
  return value < 0 ? 0 : value;
}

/// Validasi nominal terhadap sisa kewajiban termin seperti
/// `validatePaymentAgainstTerm` di web. Mengembalikan pesan kesalahan atau
/// `null` bila valid.
String? validatePaymentAgainstTerm({
  required Map<String, dynamic>? term,
  required num paymentAmount,
}) {
  if (!paymentAmount.isFinite || paymentAmount <= 0) {
    return 'Nominal pembayaran harus lebih besar dari Rp 0.';
  }
  if (term == null) return null;

  final target = _number(
    term['target_amount'] ?? term['amount'] ?? term['nominal_target'],
  );
  final verified = _number(
    term['verified_amount'] ?? term['terbayar_sah'],
  );
  final pending = _number(
    term['pending_amount'] ?? term['menunggu_verifikasi'],
  );

  num remaining;
  if (target > 0) {
    remaining = math.max(0, target - (verified + pending));
  } else if (term['remaining_amount'] != null) {
    remaining = math.max(0, _number(term['remaining_amount']) - pending);
  } else {
    remaining = 0;
  }

  if (paymentAmount > remaining) {
    return 'Nominal pembayaran (Rp ${formatRupiahNumber(paymentAmount)}) '
        'melebihi sisa kewajiban termin ini (Rp '
        '${formatRupiahNumber(remaining)}).';
  }
  return null;
}

/// Memetakan baris `v_installment_terms_summary`/`installment_terms` ke
/// representasi termin yang sama dengan `mapInstallmentTerm` di web.
Map<String, dynamic> mapInstallmentTerm(Map<String, dynamic> t) {
  final targetAmount = _number(t['target_amount'] ?? t['amount']);
  final verifiedAmount = _number(t['verified_amount']);
  final pendingAmount = _number(t['pending_amount']);
  final rawRemaining = t['remaining_amount'];
  final remainingAmount = rawRemaining == null
      ? math.max(0, targetAmount - verifiedAmount)
      : _number(rawRemaining);
  final rawStatus = _text(t['status']).trim();
  final status = rawStatus.isNotEmpty
      ? rawStatus
      : calculateTermStatus(
          targetAmount: targetAmount,
          verifiedAmount: verifiedAmount,
          pendingAmount: pendingAmount,
          dueDate: t['due_date'] == null ? null : '${t['due_date']}',
        );
  final title = _text(t['title']).trim();
  final notes = _text(t['notes']).trim();
  final termNumber = _text(t['term_number']).trim().isEmpty
      ? 1
      : _number(t['term_number']).toInt();
  final id = t['term_id'] ?? t['id'];

  return <String, dynamic>{
    'id': id,
    'term_id': id,
    'jamaah_id': t['jamaah_id'],
    'term_number': termNumber,
    'nomor_termin': termNumber,
    'title': title.isEmpty ? 'Termin' : title,
    'judul': title.isEmpty ? 'Termin' : title,
    'target_amount': targetAmount,
    'nominal_target': targetAmount,
    'amount': targetAmount,
    'due_date': t['due_date'],
    'tanggal_jatuh_tempo': t['due_date'],
    'notes': notes,
    'catatan': notes,
    'verified_amount': verifiedAmount,
    'terbayar_sah': verifiedAmount,
    'pending_amount': pendingAmount,
    'menunggu_verifikasi': pendingAmount,
    'remaining_amount': remainingAmount,
    'sisa_kewajiban': remainingAmount,
    'status': status,
    'created_by': t['created_by'],
    'created_at': t['created_at'],
    'updated_at': t['updated_at'],
  };
}

/// Nomor termin berikutnya: maksimum nomor yang ada ditambah satu, sama
/// seperti `getNextTermNumber` di `DetailJamaah.jsx`.
int nextInstallmentTermNumber(Iterable<Map<String, dynamic>> terms) {
  var maxNumber = 0;
  for (final term in terms) {
    final number = _number(term['term_number']).toInt();
    if (number > maxNumber) maxNumber = number;
  }
  return maxNumber + 1;
}

/// Batas maksimum alokasi nominal termin baru, mengikuti perhitungan
/// `maxSchedulableAmount` pada `DetailJamaah.jsx` di web SAFAR.
///
/// Total target seluruh termin + pembayaran di luar termin tidak boleh
/// melebihi harga paket. Bila harga paket belum tersedia, dipakai fallback
/// berbasis sisa tagihan.
num maxSchedulableInstallmentAmount({
  required List<Map<String, dynamic>> terms,
  required num packagePrice,
  required num totalTerbayar,
  required num pendingVerifikasi,
  required num sisaTagihan,
  required String statusPembayaran,
}) {
  final fullyPaid =
      statusPembayaran.trim() == 'Lunas' || sisaTagihan <= 0;
  if (fullyPaid) return 0;

  final termsTargetSum = terms.fold<num>(
    0,
    (sum, term) => sum + _number(term['target_amount'] ?? term['amount']),
  );
  final termsVerifiedSum = terms.fold<num>(
    0,
    (sum, term) => sum + _number(term['verified_amount']),
  );
  final termsPendingSum = terms.fold<num>(
    0,
    (sum, term) => sum + _number(term['pending_amount']),
  );

  final unlinkedVerified = math.max(
    0,
    totalTerbayar - termsVerifiedSum,
  );
  final unlinkedPending = math.max(0, pendingVerifikasi - termsPendingSum);

  if (packagePrice > 0) {
    final value =
        packagePrice -
        termsTargetSum -
        unlinkedVerified -
        unlinkedPending;
    return value > 0 ? value : 0;
  }

  final termsRemainingSum = terms.fold<num>(0, (sum, term) {
    final raw = term['remaining_amount'];
    final target = _number(term['target_amount'] ?? term['amount']);
    final verified = _number(term['verified_amount']);
    final remaining = raw == null ? math.max(0, target - verified) : _number(raw);
    return sum + remaining;
  });
  final value = sisaTagihan - termsRemainingSum - unlinkedPending;
  return value > 0 ? value : 0;
}
