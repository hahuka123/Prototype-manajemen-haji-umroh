import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/error_message.dart';
import '../core/theme/app_theme.dart';
import '../core/validation/cash_payment_payload.dart';
import '../core/validation/installment_payload.dart';
import '../data/repositories/safar_repository.dart';

class TransferProof {
  const TransferProof({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

typedef ProofPicker = Future<TransferProof?> Function();

const transferBankOptions = <String, String>{
  'Bank Syariah Indonesia (BSI)':
      'BSI (Bank Syariah Indonesia) - No. Rek: 7123-4567-89 '
          '(a.n PT Travel Haji)',
  'Bank Mandiri':
      'Bank Mandiri - No. Rek: 137-00-1234567-8 (a.n PT Travel Haji)',
  'Bank BCA': 'Bank BCA - No. Rek: 882-0192837 (a.n PT Travel Haji)',
};

num _num(dynamic value) =>
    value is num ? value : num.tryParse('${value ?? ''}') ?? 0;

String _amountText(num value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString();

String _termIdOf(Map<String, dynamic> term) =>
    '${term['term_id'] ?? term['id'] ?? ''}';

/// Dialog pengajuan pembayaran transfer untuk jamaah, mengikuti
/// `AjukanPembayaran.jsx` pada web SAFAR: default cicilan, termin belum lunas
/// dipilih otomatis, nominal mengikuti kuota efektif termin, bank tujuan
/// terbatas pilihan web, dan `installment_term_id` hanya dikirim untuk cicilan.
class TransferPaymentDialog extends StatefulWidget {
  const TransferPaymentDialog({
    required this.repository,
    required this.profileId,
    required this.remaining,
    required this.terms,
    this.pickProof,
    super.key,
  });

  final SafarRepository repository;
  final String profileId;
  final num remaining;
  final List<Map<String, dynamic>> terms;
  final ProofPicker? pickProof;

  @override
  State<TransferPaymentDialog> createState() => _TransferPaymentDialogState();
}

class _TransferPaymentDialogState extends State<TransferPaymentDialog> {
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  late final List<Map<String, dynamic>> _terms;
  String _paymentType = 'installment';
  String? _selectedTermId;
  String _bankName = transferBankOptions.keys.first;
  String? _proofName;
  Uint8List? _proofBytes;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _terms = widget.terms.map(mapInstallmentTerm).toList();
    _selectInitialTerm();
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _findTerm(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final term in _terms) {
      if (_termIdOf(term) == id) return term;
    }
    return null;
  }

  Map<String, dynamic>? _firstUnpaidTerm() {
    for (final term in _terms) {
      final status = '${term['status'] ?? ''}';
      if (status != 'paid' && _num(term['remaining_amount']) > 0) {
        return term;
      }
    }
    return null;
  }

  String _amountForTerm(Map<String, dynamic> term) {
    final effective = effectiveTermRemaining(term);
    final remainingTerm = _num(term['remaining_amount']);
    final base = effective > 0 ? effective : remainingTerm;
    return _amountText(math.min(base, widget.remaining));
  }

  void _selectInitialTerm() {
    final unpaid = _firstUnpaidTerm();
    if (unpaid != null) {
      _selectedTermId = _termIdOf(unpaid);
      _amount.text = _amountForTerm(unpaid);
    } else {
      _selectedTermId = null;
      _amount.text = _amountText(widget.remaining);
    }
  }

  void _onTypeChanged(String? value) {
    final nextType = value ?? 'installment';
    setState(() {
      _paymentType = nextType;
      _error = null;
      if (nextType == 'full') {
        _amount.text = _amountText(widget.remaining);
      } else {
        var selected = _findTerm(_selectedTermId);
        if (selected == null) {
          selected = _firstUnpaidTerm();
          _selectedTermId = selected == null ? null : _termIdOf(selected);
        }
        _amount.text = selected == null
            ? _amountText(widget.remaining)
            : _amountForTerm(selected);
      }
    });
  }

  void _onTermChanged(String? value) {
    final id = (value ?? '').trim();
    setState(() {
      _error = null;
      if (id.isEmpty) {
        _selectedTermId = null;
        return;
      }
      final term = _findTerm(id);
      if (term == null) return;
      _selectedTermId = _termIdOf(term);
      _amount.text = _amountForTerm(term);
    });
  }

  Future<TransferProof?> _defaultPickProof() async {
    final selected = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
    );
    if (selected == null) return null;
    return TransferProof(name: selected.name, bytes: await selected.readAsBytes());
  }

  Future<void> _pickProof() async {
    if (_saving) return;
    try {
      final picked = await (widget.pickProof ?? _defaultPickProof)();
      if (picked == null || !mounted) return;
      final extension = picked.name.contains('.')
          ? picked.name.split('.').last.toLowerCase()
          : '';
      if (!const ['jpg', 'jpeg', 'png', 'pdf'].contains(extension)) {
        setState(() {
          _error = 'Bukti harus JPG, PNG, atau PDF.';
        });
        return;
      }
      if (picked.bytes.isEmpty || picked.bytes.length > 5 * 1024 * 1024) {
        setState(() {
          _error = 'Ukuran bukti pembayaran maksimal 5 MB.';
        });
        return;
      }
      setState(() {
        _proofName = picked.name;
        _proofBytes = picked.bytes;
        _error = null;
      });
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Bukti tidak dapat dibaca: $error';
        });
      }
    }
  }

  String? _validateAmount(num amountValue) {
    if (!amountValue.isFinite || amountValue <= 0) {
      return 'Nominal pembayaran harus lebih besar dari Rp 0.';
    }
    if (_paymentType == 'full') {
      if (amountValue != widget.remaining) {
        return 'Bayar penuh harus sama persis dengan sisa tagihan (Rp '
            '${formatRupiahNumber(widget.remaining)}).';
      }
      return null;
    }
    if (amountValue > widget.remaining) {
      return 'Nominal pembayaran (Rp ${formatRupiahNumber(amountValue)}) '
          'melebihi sisa tagihan paket (Rp '
          '${formatRupiahNumber(widget.remaining)}).';
    }
    final term = _selectedTermId == null ? null : _findTerm(_selectedTermId);
    if (term != null) {
      final termError = validatePaymentAgainstTerm(
        term: term,
        paymentAmount: amountValue,
      );
      if (termError != null) return termError;
      final effective = effectiveTermRemaining(term);
      if (amountValue > effective) {
        return 'Nominal pembayaran (Rp ${formatRupiahNumber(amountValue)}) '
            'melebihi sisa kuota termin (Sisa kuota tersedia setelah '
            'memperhitungkan verifikasi tertunda: Rp '
            '${formatRupiahNumber(effective)}).';
      }
    }
    return null;
  }

  Future<void> _submit() async {
    if (_saving) return;
    final amountValue = num.tryParse(_amount.text.trim());
    if (amountValue == null) {
      setState(() => _error = 'Nominal pembayaran tidak valid.');
      return;
    }
    final amountError = _validateAmount(amountValue);
    if (amountError != null) {
      setState(() => _error = amountError);
      return;
    }
    if (_proofName == null || _proofBytes == null) {
      setState(() => _error = 'Bukti transfer wajib diunggah.');
      return;
    }
    if (_bankName.trim().isEmpty || _reference.text.trim().isEmpty) {
      setState(() {
        _error = 'Nama bank dan nomor referensi wajib diisi.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final jamaah = await widget.repository.jamaahForProfile(widget.profileId);
      final jamaahId = jamaah?['id'] as String?;
      if (jamaahId == null) {
        throw StateError('Data jamaah belum tersedia.');
      }
      await widget.repository.submitTransfer(
        jamaahId: jamaahId,
        remaining: widget.remaining,
        amount: amountValue,
        paymentType: _paymentType,
        installmentTermId: _paymentType == 'full' ? null : _selectedTermId,
        bankName: _bankName,
        referenceNumber: _reference.text,
        fileName: _proofName!,
        bytes: _proofBytes!,
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        'Pengajuan tersimpan, menunggu verifikasi Travel.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal mengirim pengajuan: ${friendlyError(error)}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedTerm = _selectedTermId == null
        ? null
        : _findTerm(_selectedTermId);
    return AlertDialog(
      title: const Text('Ajukan pembayaran'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sisa tagihan paket: Rp ${formatRupiahNumber(widget.remaining)}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              key: const Key('transfer-type-select'),
              child: DropdownButtonFormField<String>(
                key: ValueKey('transfer-type-$_paymentType'),
                initialValue: _paymentType,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Jenis pembayaran',
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'installment',
                    child: Text(
                      'Cicilan (Bertahap / Per Termin)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'full',
                    child: Text(
                      'Bayar Penuh (Pelunasan total)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: _saving ? null : _onTypeChanged,
              ),
            ),
            if (_paymentType == 'installment') ...[
              const SizedBox(height: 12),
              if (_terms.isEmpty)
                const Text(
                  'Belum Ada Jadwal Termin Cicilan Aktif. Pihak biro travel '
                  'belum menetapkan rencana jadwal termin untuk akun Anda. '
                  'Anda tetap dapat melanjutkan pembayaran cicilan umum '
                  '(tanpa pengikatan termin) sesuai nominal yang ditransfer.',
                  style: TextStyle(
                    color: AppTheme.muted,
                    fontSize: 12,
                    height: 1.45,
                  ),
                )
              else ...[
                Container(
                  key: const Key('transfer-term-select'),
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('transfer-term-${_selectedTermId ?? ''}'),
                    initialValue: _selectedTermId ?? '',
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Alokasi Termin Cicilan',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text(
                          '-- Tanpa Termin (Cicilan Bebas) --',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ..._terms.map((term) {
                        final id = _termIdOf(term);
                        final remaining = _num(term['remaining_amount']);
                        final paid = term['status'] == 'paid' || remaining <= 0;
                        final due = '${term['due_date'] ?? '-'}';
                        final dueLabel = due.length >= 10
                            ? due.substring(0, 10)
                            : due;
                        return DropdownMenuItem(
                          value: id,
                          enabled: !paid,
                          child: Text(
                            'Termin #${term['term_number']}: ${term['title']} '
                            '— ${paid ? '[LUNAS]' : 'Sisa Rp ${formatRupiahNumber(remaining)}'} '
                            '(Jatuh tempo: $dueLabel)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                    ],
                    onChanged: _saving ? null : _onTermChanged,
                  ),
                ),
                if (selectedTerm != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xffeff6ff),
                      border: Border.all(color: const Color(0xffbfdbfe)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Termin #${selectedTerm['term_number']}: '
                          '${selectedTerm['title']}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                            color: Color(0xff1e40af),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Target: Rp '
                          '${formatRupiahNumber(_num(selectedTerm['target_amount']))} · '
                          'Terbayar Sah: Rp '
                          '${formatRupiahNumber(_num(selectedTerm['verified_amount']))}\n'
                          'Sisa Kewajiban: Rp '
                          '${formatRupiahNumber(_num(selectedTerm['remaining_amount']))}'
                          '${_num(selectedTerm['pending_amount']) > 0 ? ' · Menunggu Verifikasi: Rp ${formatRupiahNumber(_num(selectedTerm['pending_amount']))}' : ''}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xff1e40af),
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('transfer-amount-field'),
              controller: _amount,
              enabled: _paymentType != 'full' && !_saving,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Nominal Transfer (Rp)',
                helperText: _paymentType == 'full'
                    ? 'Nominal otomatis sama persis dengan sisa tagihan'
                    : 'Masukkan nominal cicilan yang Anda transfer',
              ),
            ),
            const SizedBox(height: 12),
            Container(
              key: const Key('transfer-bank-select'),
              child: DropdownButtonFormField<String>(
                initialValue: _bankName,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Rekening Bank Tujuan Biro Travel',
                ),
                items: transferBankOptions.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                        _bankName = value ?? _bankName;
                      }),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('transfer-reference-field'),
              controller: _reference,
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Nomor Referensi Transfer / No. Resi',
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('transfer-proof-picker'),
              onPressed: _saving ? null : _pickProof,
              icon: const Icon(Icons.attach_file),
              label: Text(
                _proofName ??
                    'Pilih bukti transfer (JPG/PNG/PDF, maks. 5 MB)',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_error case final errorMessage?) ...[
              const SizedBox(height: 10),
              Text(
                errorMessage,
                key: const Key('transfer-error-text'),
                style: const TextStyle(color: AppTheme.danger, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('transfer-submit-button'),
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Kirim'),
        ),
      ],
    );
  }
}
