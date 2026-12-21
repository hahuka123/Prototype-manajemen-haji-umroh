import 'package:material_ui/material_ui.dart';

import '../core/error_message.dart';
import '../core/theme/app_theme.dart';
import '../core/validation/cash_payment_payload.dart';
import '../data/repositories/safar_repository.dart';

String _dateOnly(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

num _number(dynamic value) =>
    value is num ? value : num.tryParse('${value ?? ''}') ?? 0;

String _termIdOf(Map<String, dynamic> term) =>
    '${term['term_id'] ?? term['id'] ?? ''}';

/// Bottom sheet formulir "Catat Pembayaran Tunai (Cash)" untuk role Travel.
///
/// Transaksi tunai yang disimpan langsung berstatus `verified` di server
/// (aturan trigger pembayaran cash), nominal dibatasi sisa tagihan jamaah,
/// dan alokasi termin memakai validasi kuota efektif yang sama dengan web.
class CashPaymentSheet extends StatefulWidget {
  const CashPaymentSheet({
    required this.repository,
    required this.profileId,
    required this.billing,
    required this.terms,
    super.key,
  });

  final SafarRepository repository;
  final String profileId;
  final List<Map<String, dynamic>> billing;
  final List<Map<String, dynamic>> terms;

  @override
  State<CashPaymentSheet> createState() => _CashPaymentSheetState();
}

class _CashPaymentSheetState extends State<CashPaymentSheet> {
  late String _selectedJamaahId;
  final _amount = TextEditingController();
  final _date = TextEditingController(text: _dateOnly(DateTime.now()));
  final _notes = TextEditingController(text: 'Pembayaran tunai di kantor biro');
  String _paymentType = 'installment';
  String _selectedTermId = '';
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedJamaahId = widget.billing.isEmpty
        ? ''
        : '${widget.billing.first['jamaah_id'] ?? ''}';
  }

  @override
  void dispose() {
    _amount.dispose();
    _date.dispose();
    _notes.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get _selectedBilling {
    for (final row in widget.billing) {
      if ('${row['jamaah_id'] ?? ''}' == _selectedJamaahId) return row;
    }
    return null;
  }

  num get _remaining => _number(_selectedBilling?['sisa_tagihan']);

  List<Map<String, dynamic>> get _selectedTerms => widget.terms
      .where(
        (term) => '${term['jamaah_id'] ?? ''}' == _selectedJamaahId,
      )
      .toList();

  void _selectJamaah(String? value) {
    setState(() {
      _selectedJamaahId = value ?? '';
      _selectedTermId = '';
      _error = null;
      final remaining = _remaining;
      _amount.text = _paymentType == 'full' && remaining > 0
          ? '${remaining.round()}'
          : '';
    });
  }

  void _setType(String type) {
    if (_remaining <= 0) return;
    setState(() {
      _paymentType = type;
      _error = null;
      if (type == 'full') {
        _selectedTermId = '';
        _amount.text = '${_remaining.round()}';
      } else {
        _amount.text = '';
      }
    });
  }

  void _selectTerm(String? value) {
    setState(() {
      _selectedTermId = value ?? '';
      _error = null;
      if (_selectedTermId.isEmpty) return;
      for (final term in _selectedTerms) {
        if (_termIdOf(term) != _selectedTermId) continue;
        final termRemaining = _number(term['remaining_amount']);
        if (termRemaining > 0) {
          final currentRemaining = _remaining;
          final cap = termRemaining < currentRemaining
              ? termRemaining
              : currentRemaining;
          _amount.text = '${cap.round()}';
          _notes.text =
              'Pembayaran tunai Termin #${term['term_number'] ?? ''}: '
              '${term['title'] ?? ''}';
        }
        break;
      }
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 5, 1, 1);
    final last = DateTime(now.year + 5, 12, 31);
    var initial = DateTime.tryParse(_date.text.trim()) ?? now;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: 'Pilih tanggal transaksi tunai',
    );
    if (picked == null || !mounted) return;
    setState(() => _date.text = _dateOnly(picked));
  }

  Future<void> _submit() async {
    if (_saving) return;
    final billing = _selectedBilling;
    if (_selectedJamaahId.isEmpty || billing == null) {
      setState(() => _error = 'Pilih jamaah sebelum mencatat pembayaran.');
      return;
    }
    final remaining = _remaining;
    final amount = num.tryParse(_amount.text.trim());
    if (amount == null) {
      setState(() => _error = 'Nominal pembayaran tidak valid.');
      return;
    }
    final validation = validateCashPayment(
      paymentType: _paymentType,
      amount: amount,
      remaining: remaining,
    );
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    String? dateText;
    try {
      dateText = sanitizeCashPaymentDate(_date.text);
    } catch (error) {
      setState(() => _error = friendlyError(error));
      return;
    }
    String? termId;
    if (_paymentType == 'installment' && _selectedTermId.isNotEmpty) {
      Map<String, dynamic>? selectedTerm;
      for (final term in _selectedTerms) {
        if (_termIdOf(term) == _selectedTermId) {
          selectedTerm = term;
          break;
        }
      }
      final termError = validateTermPaymentEligibility(
        selectedTerm,
        jamaahId: _selectedJamaahId,
        amount: amount,
      );
      if (termError != null) {
        setState(() => _error = termError);
        return;
      }
      termId = _selectedTermId;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.submitCash(
        profileId: widget.profileId,
        jamaahId: _selectedJamaahId,
        paymentType: _paymentType,
        amount: amount,
        installmentTermId: termId,
        paymentDate: dateText,
        notes: _notes.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        'Pembayaran tunai berhasil dicatat dan langsung terverifikasi.',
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
    final billing = widget.billing;
    final selected = _selectedBilling;
    final remaining = _remaining;
    final terms = _selectedTerms;
    final isFull = _paymentType == 'full';
    final paidOff = remaining <= 0;
    final height = MediaQuery.of(context).size.height;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: height * 0.9,
        child: Column(
          children: [
            _CashHeader(
              onClose: _saving ? null : () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _CashRuleBanner(),
                    const SizedBox(height: 14),
                    if (billing.isEmpty)
                      const _CashEmpty()
                    else ...[
                      DropdownButtonFormField<String>(
                        key: ValueKey('cash-jamaah-$_selectedJamaahId'),
                        initialValue: _selectedJamaahId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Pilih Jamaah',
                        ),
                        items: billing.map((row) {
                          final id = '${row['jamaah_id'] ?? ''}';
                          final packageName = row['package_name'] ?? '-';
                          final sisa = formatRupiahNumber(
                            _number(row['sisa_tagihan']),
                          );
                          return DropdownMenuItem<String>(
                            value: id,
                            child: Text(
                              '${row['full_name'] ?? 'Jamaah'} '
                              '($packageName · Sisa: Rp $sisa)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: _saving ? null : _selectJamaah,
                      ),
                      const SizedBox(height: 12),
                      if (paidOff && selected != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.statusVerifiedSurface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.statusVerifiedBorder,
                            ),
                          ),
                          child: const Text(
                            'Jamaah ini sudah Lunas.',
                            style: TextStyle(
                              color: AppTheme.statusVerifiedText,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      const Text(
                        'Jenis Pembayaran',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('Cicilan (Sebagian Tagihan)'),
                            selected: _paymentType == 'installment',
                            onSelected: paidOff || _saving
                                ? null
                                : (value) {
                                    if (value) _setType('installment');
                                  },
                          ),
                          ChoiceChip(
                            label: const Text(
                              'Bayar Penuh (Pelunasan Otomatis)',
                            ),
                            selected: _paymentType == 'full',
                            onSelected: paidOff || _saving
                                ? null
                                : (value) {
                                    if (value) _setType('full');
                                  },
                          ),
                        ],
                      ),
                      if (_paymentType == 'installment') ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: ValueKey(
                            'cash-term-$_selectedJamaahId-$_selectedTermId',
                          ),
                          initialValue: _selectedTermId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Alokasi Termin Cicilan (Opsional)',
                          ),
                          items: [
                            const DropdownMenuItem<String>(
                              value: '',
                              child: Text(
                                '-- Pembayaran Bebas (Tanpa Alokasi Termin) --',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...terms.map((term) {
                              final id = _termIdOf(term);
                              final sisa = formatRupiahNumber(
                                _number(term['remaining_amount']),
                              );
                              return DropdownMenuItem<String>(
                                value: id,
                                child: Text(
                                  'Termin #${term['term_number'] ?? '-'}: '
                                  '${term['title'] ?? 'Termin'} '
                                  '(Sisa: Rp $sisa · Status: '
                                  '${term['status'] ?? '-'})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }),
                          ],
                          onChanged: _saving || paidOff ? null : _selectTerm,
                        ),
                        if (terms.isEmpty) ...[
                          const SizedBox(height: 6),
                          const Text(
                            'Jamaah ini belum memiliki jadwal termin cicilan. '
                            'Pembayaran akan dicatat sebagai cicilan umum.',
                            style: TextStyle(
                              color: AppTheme.muted,
                              fontSize: 11.5,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('cash-amount-field'),
                        controller: _amount,
                        enabled: !isFull && !paidOff && !_saving,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: isFull
                              ? 'Nominal Pembayaran (Rp) '
                                    '(Otomatis Sisa Tagihan)'
                              : 'Nominal Pembayaran (Rp)',
                          helperText:
                              'Maksimal nominal input: '
                              'Rp ${formatRupiahNumber(remaining)}',
                          helperMaxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('cash-date-field'),
                        controller: _date,
                        enabled: !_saving && !paidOff,
                        decoration: InputDecoration(
                          labelText: 'Tanggal Transaksi Tunai',
                          hintText: 'YYYY-MM-DD',
                          suffixIcon: IconButton(
                            tooltip: 'Pilih tanggal transaksi',
                            onPressed: _saving || paidOff ? null : _pickDate,
                            icon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('cash-notes-field'),
                        controller: _notes,
                        enabled: !_saving && !paidOff,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Catatan Kwitansi / Keterangan',
                          hintText:
                              'Contoh: Diterima oleh staf kasir kantor pusat',
                        ),
                      ),
                      if (_error case final error?) ...[
                        const SizedBox(height: 10),
                        Text(
                          error,
                          key: const Key('cash-error-text'),
                          style: const TextStyle(
                            color: AppTheme.danger,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Batal'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('cash-submit-button'),
                        onPressed: _saving || billing.isEmpty || paidOff
                            ? null
                            : _submit,
                        icon: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.payments_outlined, size: 18),
                        label: Text(
                          _saving
                              ? 'Menyimpan...'
                              : 'Simpan Transaksi Cash (Verified)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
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
}

class _CashHeader extends StatelessWidget {
  const _CashHeader({required this.onClose});

  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 14, 8, 10),
    child: Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Catat Pembayaran Tunai (Cash)',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Catat transaksi saat jamaah menyerahkan uang fisik di kantor biro Travel.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: AppTheme.muted),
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

class _CashRuleBanner extends StatelessWidget {
  const _CashRuleBanner();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppTheme.statusPendingSurface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppTheme.statusPendingBorder),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.info_outline_rounded,
          size: 18,
          color: AppTheme.statusPendingText,
        ),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            'Rule Pembayaran Cash: Transaksi cash yang Anda catat akan '
            'langsung berstatus Terverifikasi (Verified) dan otomatis '
            'mengurangi sisa tagihan jamaah seketika.',
            style: TextStyle(
              color: AppTheme.statusPendingText,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CashEmpty extends StatelessWidget {
  const _CashEmpty();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppTheme.border),
    ),
    child: const Column(
      children: [
        Icon(
          Icons.people_outline_rounded,
          size: 28,
          color: AppTheme.muted,
        ),
        SizedBox(height: 10),
        Text(
          'Belum ada jamaah yang dapat dipilih',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: AppTheme.ink,
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Tambahkan jamaah terlebih dahulu sebelum mencatat pembayaran tunai.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.4),
        ),
      ],
    ),
  );
}
