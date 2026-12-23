import 'package:material_ui/material_ui.dart';

import '../core/error_message.dart';
import '../core/theme/app_theme.dart';
import '../core/validation/cash_payment_payload.dart';
import '../core/validation/installment_payload.dart';
import '../data/repositories/safar_repository.dart';

Map<String, dynamic> _asMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

String _text(dynamic value) => value == null ? '' : '$value';

String _dateOnly(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

num _number(dynamic value) =>
    value is num ? value : num.tryParse('${value ?? ''}') ?? 0;

String _termStatusLabel(dynamic status) => switch (_text(status).trim()) {
  'paid' => 'Lunas',
  'pending' => 'Menunggu Verifikasi',
  'overdue' => 'Jatuh Tempo',
  'unpaid' => 'Belum Dibayar',
  '' => '-',
  final other => other,
};

/// Bottom sheet pengelolaan jadwal termin cicilan jamaah untuk role Travel,
/// mengikuti aturan `installmentService.js` dan `DetailJamaah.jsx` pada web:
/// Travel dapat menambah, mengubah, dan menghapus termin milik jamaah
/// tenant-nya; batas alokasi tidak melebihi harga paket dikurangi pembayaran
/// di luar termin; termin dengan transaksi `verified`/`pending` tidak dapat
/// dihapus.
class InstallmentTermsSheet extends StatefulWidget {
  const InstallmentTermsSheet({
    required this.repository,
    required this.profileId,
    required this.jamaah,
    super.key,
  });

  final SafarRepository repository;
  final String profileId;
  final Map<String, dynamic> jamaah;

  @override
  State<InstallmentTermsSheet> createState() => _InstallmentTermsSheetState();
}

class _InstallmentTermsSheetState extends State<InstallmentTermsSheet> {
  List<Map<String, dynamic>> _terms = const [];
  Map<String, dynamic> _billing = const {};
  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  String? _formError;
  String? _actionError;
  String? _notice;
  String? _lastMessage;
  bool _formOpen = false;
  String? _editingId;

  final _termNumber = TextEditingController();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _dueDate = TextEditingController();
  final _notes = TextEditingController();

  String get _jamaahId => _text(widget.jamaah['id']);

  String get _jamaahName {
    final profiles = _asMap(widget.jamaah['profiles']);
    final name = _text(profiles['full_name']).trim();
    return name.isEmpty ? 'Jamaah' : name;
  }

  String get _packageName {
    final packages = _asMap(widget.jamaah['packages']);
    final name = _text(packages['name']).trim();
    return name.isEmpty ? 'Paket belum dipilih' : name;
  }

  num get _packagePrice =>
      _number(_asMap(widget.jamaah['packages'])['price']);

  num get _maxSchedulable => maxSchedulableInstallmentAmount(
    terms: _terms,
    packagePrice: _packagePrice,
    totalTerbayar: _number(_billing['total_terbayar']),
    pendingVerifikasi: _number(_billing['pending_verifikasi']),
    sisaTagihan: _number(_billing['sisa_tagihan']),
    statusPembayaran: _text(_billing['status_pembayaran']),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _termNumber.dispose();
    _title.dispose();
    _amount.dispose();
    _dueDate.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final values = await Future.wait([
        widget.repository.getInstallmentTerms(_jamaahId),
        widget.repository.getJamaahBillingSummary(_jamaahId),
      ]);
      if (!mounted) return;
      setState(() {
        _terms = (values[0] as List<Map<String, dynamic>>)
            .map(mapInstallmentTerm)
            .toList();
        _billing = values[1] == null
            ? const <String, dynamic>{}
            : Map<String, dynamic>.from(values[1] as Map);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = friendlyError(error);
      });
    }
  }

  void _openForm([Map<String, dynamic>? term]) {
    final editing = term != null;
    final nextNumber = editing
        ? _number(term['term_number']).toInt()
        : nextInstallmentTermNumber(_terms);
    final maxAmount = _maxSchedulable;
    setState(() {
      _formOpen = true;
      _editingId = editing ? _text(term['term_id'] ?? term['id']) : null;
      _formError = null;
      _actionError = null;
      _notice = null;
      _termNumber.text = '$nextNumber';
      _title.text =
          editing ? _text(term['title']) : 'Cicilan Tahap $nextNumber';
      _amount.text = editing
          ? _number(term['target_amount'] ?? term['amount']).toString()
          : (maxAmount > 0 ? maxAmount.toString() : '');
      _dueDate.text = editing
          ? _text(term['due_date']).length >= 10
                ? _text(term['due_date']).substring(0, 10)
                : _text(term['due_date'])
          : defaultInstallmentDueDate();
      _notes.text = term == null ? '' : _text(term['notes']);
    });
  }

  void _closeForm() {
    if (_saving) return;
    setState(() {
      _formOpen = false;
      _editingId = null;
      _formError = null;
    });
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 1, 1, 1);
    final last = DateTime(now.year + 10, 12, 31);
    var initial = DateTime.tryParse(_dueDate.text.trim()) ?? now;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: 'Pilih tanggal jatuh tempo termin',
    );
    if (picked == null || !mounted) return;
    setState(() => _dueDate.text = _dateOnly(picked));
  }

  Future<void> _submitForm() async {
    if (_saving) return;
    final editingId = _editingId;
    final termNumber = num.tryParse(_termNumber.text.trim());
    final title = _title.text.trim();
    final amount = num.tryParse(_amount.text.trim());
    final dueDate = _dueDate.text.trim();
    final notes = _notes.text.trim();

    String? error;
    if (termNumber == null ||
        termNumber <= 0 ||
        termNumber != termNumber.roundToDouble()) {
      error = 'Nomor urut termin harus berupa bilangan bulat positif (>= 1).';
    }
    if (error == null) {
      final duplicate = _terms.any(
        (term) =>
            _number(term['term_number']).toInt() == termNumber!.round() &&
            _text(term['term_id'] ?? term['id']) != (editingId ?? ''),
      );
      if (duplicate) {
        error =
            'Nomor termin #${termNumber!.round()} sudah digunakan untuk '
            'jamaah ini. Harap gunakan nomor termin lain.';
      }
    }
    if (error == null && title.isEmpty) {
      error = 'Judul / keterangan termin cicilan wajib diisi.';
    }
    if (error == null && (amount == null || amount <= 0)) {
      error = 'Nominal target termin harus berupa angka positif lebih besar '
          'dari Rp 0.';
    }
    if (error == null && editingId == null) {
      final maxAmount = _maxSchedulable;
      if (maxAmount <= 0) {
        error =
            'Seluruh tagihan jamaah sudah lunas atau sudah terjadwal penuh '
            'ke dalam termin.';
      } else if (amount! > maxAmount) {
        error =
            'Nominal target (Rp ${formatRupiahNumber(amount)}) melebihi sisa '
            'alokasi tagihan yang diperbolehkan (Rp '
            '${formatRupiahNumber(maxAmount)}).';
      }
    }
    if (error == null &&
        !RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(dueDate)) {
      error =
          'Tanggal jatuh tempo wajib diisi dengan format YYYY-MM-DD yang valid.';
    }
    if (error != null) {
      setState(() => _formError = error);
      return;
    }

    final payload = <String, dynamic>{
      'jamaah_id': _jamaahId,
      'term_number': termNumber!.round(),
      'title': title,
      'amount': amount!,
      'due_date': dueDate,
      'notes': notes.isEmpty ? null : notes,
    };
    final validationErrors = validateTermInput(payload);
    if (validationErrors.isNotEmpty) {
      setState(() => _formError = validationErrors.join(' '));
      return;
    }

    setState(() {
      _saving = true;
      _formError = null;
      _actionError = null;
      _notice = null;
    });
    try {
      final String message;
      if (editingId == null) {
        await widget.repository.createInstallmentTerm(
          profileId: widget.profileId,
          payload: payload,
        );
        message =
            'Termin #${termNumber.round()} ("$title") sebesar Rp '
            '${formatRupiahNumber(amount)} berhasil ditambahkan!';
      } else {
        await widget.repository.updateInstallmentTerm(
          termId: editingId,
          payload: payload,
        );
        message = 'Termin #${termNumber.round()} ("$title") berhasil '
            'diperbarui.';
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _formOpen = false;
        _editingId = null;
        _notice = message;
        _lastMessage = message;
      });
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _formError = friendlyError(error);
      });
    }
  }

  Future<void> _deleteTerm(Map<String, dynamic> term) async {
    if (_saving) return;
    final id = _text(term['term_id'] ?? term['id']);
    final number = _number(term['term_number']).toInt();
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            content: Text(
              'Hapus Termin #$number "${_text(term['title'])}"? Termin yang '
              'memiliki pembayaran terverifikasi atau menunggu verifikasi '
              'tidak dapat dihapus.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
                child: const Text('Hapus'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() {
      _saving = true;
      _actionError = null;
      _notice = null;
    });
    try {
      await widget.repository.deleteInstallmentTerm(termId: id);
      final message = 'Termin #$number berhasil dihapus.';
      if (!mounted) return;
      setState(() {
        _saving = false;
        _notice = message;
        _lastMessage = message;
        if (_editingId == id) {
          _formOpen = false;
          _editingId = null;
        }
      });
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _actionError = friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final paidCount = _terms
        .where((term) => _text(term['status']) == 'paid')
        .length;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 8, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Termin Cicilan',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$_jamaahName · $_packageName',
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
                      key: const Key('close-installment-terms'),
                      tooltip: 'Tutup',
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(_lastMessage),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: _loading
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : _loadError != null
                      ? Column(
                          children: [
                            _Banner(
                              message: 'Termin gagal dimuat: $_loadError',
                              error: true,
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _load,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Coba lagi'),
                            ),
                          ],
                        )
                      : _buildBody(paidCount),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(int paidCount) {
    final maxAmount = _maxSchedulable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('installment-summary'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.green.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.green.withValues(alpha: 0.2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$paidCount dari ${_terms.length} Termin Lunas',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Maks. Alokasi Termin Baru: Rp '
                '${formatRupiahNumber(maxAmount)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (_notice case final notice?)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Banner(message: notice),
          ),
        if (_actionError case final actionError?)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Banner(
              key: const Key('installment-term-action-error'),
              message: actionError,
              error: true,
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('add-installment-term'),
            onPressed: _saving ? null : () => _openForm(),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Tambah Termin'),
          ),
        ),
        if (_formOpen) ...[
          const SizedBox(height: 12),
          _buildForm(),
        ],
        const SizedBox(height: 14),
        const Text(
          'Jadwal Termin Cicilan',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14,
            color: AppTheme.ink,
          ),
        ),
        const SizedBox(height: 8),
        if (_terms.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Belum ada jadwal termin cicilan untuk jamaah ini. Tambahkan '
              'termin untuk membuat jadwal cicilan.',
              style: TextStyle(color: AppTheme.muted, fontSize: 12.5),
            ),
          )
        else
          ..._terms.map(_termCard),
      ],
    );
  }

  Widget _termCard(Map<String, dynamic> term) {
    final id = _text(term['term_id'] ?? term['id']);
    final number = _number(term['term_number']).toInt();
    final notes = _text(term['notes']).trim();
    final due = _text(term['due_date']);
    final dueLabel = due.length >= 10 ? due.substring(0, 10) : due;
    return Container(
      key: Key('term-card-$id'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Termin #$number · ${_text(term['title'])}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppTheme.ink,
                  ),
                ),
              ),
              Text(
                _termStatusLabel(term['status']),
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Target: Rp ${formatRupiahNumber(_number(term['target_amount']))}'
            ' · Terbayar Sah: Rp '
            '${formatRupiahNumber(_number(term['verified_amount']))}\n'
            'Menunggu Verifikasi: Rp '
            '${formatRupiahNumber(_number(term['pending_amount']))}'
            ' · Sisa: Rp '
            '${formatRupiahNumber(_number(term['remaining_amount']))}\n'
            'Jatuh tempo: $dueLabel'
            '${notes.isEmpty ? '' : '\nCatatan: $notes'}',
            style: const TextStyle(
              fontSize: 11.5,
              color: AppTheme.muted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: Key('edit-term-$id'),
                onPressed: _saving ? null : () => _openForm(term),
                child: const Text('Edit'),
              ),
              TextButton(
                key: Key('delete-term-$id'),
                onPressed: _saving ? null : () => _deleteTerm(term),
                style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
                child: const Text('Hapus'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return Container(
      key: const Key('installment-term-form'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xfff8faf9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _editingId == null
                ? 'Tambah Jadwal Termin Cicilan'
                : 'Edit Termin #${_termNumber.text}',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('term-number-field'),
            controller: _termNumber,
            enabled: !_saving,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'No. Termin *'),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('term-title-field'),
            controller: _title,
            enabled: !_saving,
            decoration: const InputDecoration(
              labelText: 'Judul / Keterangan Termin *',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('term-amount-field'),
            controller: _amount,
            enabled: !_saving,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Nominal Target Termin (Rp) *',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('term-due-date-field'),
            controller: _dueDate,
            enabled: !_saving,
            decoration: InputDecoration(
              labelText: 'Tanggal Jatuh Tempo (YYYY-MM-DD) *',
              suffixIcon: IconButton(
                tooltip: 'Pilih tanggal jatuh tempo',
                onPressed: _saving ? null : _pickDueDate,
                icon: const Icon(Icons.event_outlined),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('term-notes-field'),
            controller: _notes,
            enabled: !_saving,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Catatan tambahan termin cicilan',
            ),
          ),
          if (_formError case final formError?) ...[
            const SizedBox(height: 10),
            _Banner(
              key: const Key('installment-term-form-error'),
              message: formError,
              error: true,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: const Key('cancel-term-button'),
                onPressed: _saving ? null : _closeForm,
                child: const Text('Batal'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('save-term-button'),
                onPressed: _saving ? null : _submitForm,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Simpan Termin'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.message,
    this.error = false,
    super.key,
  });

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final color = error ? AppTheme.danger : const Color(0xff065f46);
    final background = error
        ? const Color(0xfffff1f0)
        : const Color(0xffecfdf5);
    final border = error ? const Color(0xfffecdca) : const Color(0xffa7f3d0);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Text(
        message,
        style: TextStyle(color: color, fontSize: 12, height: 1.4),
      ),
    );
  }
}
