import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../core/validation/input_validation.dart';
import '../data/repositories/safar_repository.dart';

class SectionPage extends StatefulWidget {
  const SectionPage({
    required this.role,
    required this.profile,
    required this.section,
    required this.repository,
    super.key,
  });

  final String role;
  final Map<String, dynamic> profile;
  final String section;
  final SafarRepository repository;

  @override
  State<SectionPage> createState() => _SectionPageState();
}

class _SectionPageState extends State<SectionPage> {
  late Future<Map<String, dynamic>> _data;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _data = widget.repository.loadSection(
        widget.role,
        widget.section,
        widget.profile['id'] as String,
      );
    });
  }

  Future<void> _runAction(
    Future<void> Function() action,
    String success,
  ) async {
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(success)));
      _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Aksi gagal: $error'),
          backgroundColor: const Color(0xffb42318),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _StateMessage(
            icon: Icons.cloud_off_outlined,
            title: 'Data belum dapat dimuat',
            message: '${snapshot.error}',
            action: OutlinedButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba lagi'),
            ),
          );
        }

        final data = snapshot.data ?? const <String, dynamic>{};
        final summary = Map<String, dynamic>.from(
          data['summary'] as Map? ?? const {},
        );
        final items = _rows(data['items']);
        final notice = data['notice'] as String?;

        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
              _PageHeading(
                title: _heading,
                subtitle: _subtitle,
                trailing: widget.section == 'Notifikasi' && items.isNotEmpty
                    ? TextButton(
                        onPressed: () => _runAction(
                          widget.repository.markAllNotificationsRead,
                          'Semua notifikasi ditandai dibaca.',
                        ),
                        child: const Text('Baca semua'),
                      )
                    : null,
              ),
              if (notice case final noticeMessage?) ...[
                const SizedBox(height: 8),
                _Notice(message: noticeMessage),
              ],
              const SizedBox(height: 14),
              if (widget.section == 'Beranda')
                _buildDashboard(summary, data, items)
              else if (widget.section == 'Profil')
                _buildProfile(summary, items)
              else if (widget.section == 'Dokumen')
                _buildDocuments(items)
              else if (widget.section == 'Tagihan' ||
                  widget.section == 'Pembayaran')
                _buildPayments(summary, items, _rows(data['terms']))
              else
                _buildItems(items),
            ],
          ),
        );
      },
    );
  }

  String get _heading => switch (widget.section) {
    'Beranda' => 'Assalamu’alaikum',
    'Profil' => 'Profil saya',
    'Jamaah' => 'Data jamaah',
    'Paket' => 'Paket perjalanan',
    'Dokumen' => 'Dokumen perjalanan',
    'Tagihan' || 'Pembayaran' => 'Tagihan & pembayaran',
    'Jadwal' => 'Jadwal perjalanan',
    'Notifikasi' => 'Notifikasi',
    'Travel' => 'Daftar Travel',
    'Pengguna' => 'Pengguna SAFAR',
    _ => 'SAFAR',
  };

  String get _subtitle => switch (widget.section) {
    'Beranda' => widget.profile['full_name'] as String? ?? 'Selamat datang',
    'Dokumen' =>
      widget.role == 'jamaah'
          ? 'Pantau status verifikasi berkas Anda.'
          : 'Periksa dokumen yang menunggu verifikasi.',
    'Tagihan' ||
    'Pembayaran' => 'Pembayaran baru dianggap sah setelah diverifikasi Travel.',
    'Notifikasi' => 'Pemberitahuan terkait akun dan perjalanan Anda.',
    _ => 'Informasi dari akun SAFAR yang terhubung.',
  };

  Widget _buildDashboard(
    Map<String, dynamic> summary,
    Map<String, dynamic> data,
    List<Map<String, dynamic>> items,
  ) {
    if (widget.role == 'jamaah') {
      final billing = summary;
      final docs = _rows(data['documents']);
      final percentage = InputValidation.verifiedDocumentPercentage(docs);
      final jamaah = Map<String, dynamic>.from(
        data['jamaah'] as Map? ?? const {},
      );
      final package = Map<String, dynamic>.from(
        jamaah['packages'] as Map? ?? const {},
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MetricGrid(
            values: [
              _Metric(
                'Sisa tagihan',
                _rupiah(billing['sisa_tagihan']),
                Icons.account_balance_wallet_outlined,
              ),
              _Metric(
                'Dokumen terverifikasi',
                '$percentage%',
                Icons.verified_outlined,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _InfoCard(
            title: package['name'] as String? ?? 'Paket belum dipilih',
            subtitle: package['departure_date'] == null
                ? 'Informasi keberangkatan belum tersedia.'
                : 'Berangkat ${_date(package['departure_date'])} · Pulang ${_date(package['return_date'])}',
            icon: Icons.flight_takeoff_rounded,
          ),
          const SizedBox(height: 20),
          const _SectionTitle('Agenda terdekat'),
          if (items.isEmpty)
            const _EmptyCard(message: 'Belum ada agenda perjalanan.')
          else
            ...items.map(_scheduleCard),
          const SizedBox(height: 10),
          const Text(
            'Persentase dokumen menghitung berkas berstatus Lengkap saja. '
            'Berkas yang menunggu verifikasi belum dianggap terverifikasi.',
            style: TextStyle(
              color: Color(0xff64746c),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      );
    }
    if (widget.role == 'travel') {
      final travel = Map<String, dynamic>.from(
        summary['travel'] as Map? ?? const {},
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InfoCard(
            title: travel['name'] as String? ?? 'Profil Travel',
            subtitle: 'Status: ${_statusLabel(travel['verification_status'])}',
            icon: Icons.apartment_rounded,
          ),
          const SizedBox(height: 14),
          _MetricGrid(
            values: [
              _Metric(
                'Jamaah',
                '${summary['jamaah'] ?? 0}',
                Icons.groups_outlined,
              ),
              _Metric(
                'Paket',
                '${summary['packages'] ?? 0}',
                Icons.card_travel_outlined,
              ),
              _Metric(
                'Dokumen menunggu',
                '${summary['documents'] ?? 0}',
                Icons.folder_outlined,
              ),
              _Metric(
                'Transfer menunggu',
                '${summary['payments'] ?? 0}',
                Icons.payments_outlined,
              ),
            ],
          ),
        ],
      );
    }
    return _MetricGrid(
      values: [
        _Metric(
          'Travel',
          '${summary['travels'] ?? 0}',
          Icons.apartment_outlined,
        ),
        _Metric(
          'Menunggu verifikasi',
          '${summary['pending'] ?? 0}',
          Icons.hourglass_top,
        ),
        _Metric(
          'Terverifikasi',
          '${summary['verified'] ?? 0}',
          Icons.verified_outlined,
        ),
        _Metric('Pengguna', '${summary['users'] ?? 0}', Icons.people_outline),
        _Metric(
          'Paket',
          '${summary['packages'] ?? 0}',
          Icons.card_travel_outlined,
        ),
      ],
    );
  }

  Widget _buildProfile(
    Map<String, dynamic> summary,
    List<Map<String, dynamic>> items,
  ) {
    final extra = items.isEmpty ? const <String, dynamic>{} : items.first;
    final package = Map<String, dynamic>.from(
      extra['packages'] as Map? ?? const {},
    );
    return Column(
      children: [
        _InfoCard(
          title: summary['full_name'] as String? ?? 'Nama belum tersedia',
          subtitle:
              '${_roleName(summary['role'])}\n${summary['phone'] ?? 'Nomor telepon belum tersedia'}',
          icon: Icons.person_outline,
        ),
        if (widget.role == 'jamaah' && extra.isNotEmpty) ...[
          const SizedBox(height: 12),
          _InfoCard(
            title: 'Data perjalanan',
            subtitle:
                'Status jamaah: ${_statusLabel(extra['status'])}\nPaket: ${package['name'] ?? 'Belum dipilih'}',
            icon: Icons.badge_outlined,
          ),
          const SizedBox(height: 12),
          _InfoCard(
            title: 'Data identitas',
            subtitle: [
              if (extra['nik'] != null) 'NIK: ${extra['nik']}',
              if (extra['passport_number'] != null)
                'Paspor: ${extra['passport_number']}',
              if (extra['birth_date'] != null)
                'Tanggal lahir: ${_date(extra['birth_date'])}',
              if (extra['gender'] != null) 'Jenis kelamin: ${extra['gender']}',
              if (extra['address'] != null) 'Alamat: ${extra['address']}',
              if (extra['phone'] != null) 'Telepon: ${extra['phone']}',
            ].join('\n'),
            icon: Icons.assignment_ind_outlined,
          ),
        ],
        if (widget.role == 'travel' && extra.isNotEmpty) ...[
          const SizedBox(height: 12),
          _InfoCard(
            title: extra['name'] as String? ?? 'Profil Travel',
            subtitle:
                'Status verifikasi: ${_statusLabel(extra['verification_status'])}',
            icon: Icons.apartment_outlined,
          ),
        ],
        const SizedBox(height: 12),
        const _Notice(
          message: 'Perubahan profil dan pengelolaan akun dilakukan melalui alur yang tersedia pada aplikasi Web SAFAR.',
        ),
      ],
    );
  }

  Widget _buildDocuments(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return const _EmptyCard(message: 'Tidak ada dokumen untuk ditampilkan.');
    }
    return Column(
      children: items.map((item) {
        final type = item['document_type'] as String? ?? '';
        final status = item['status'] as String? ?? 'Belum Ada';
        final jamaah = Map<String, dynamic>.from(
          item['jamaah'] as Map? ?? const {},
        );
        final profile = Map<String, dynamic>.from(
          jamaah['profiles'] as Map? ?? const {},
        );
        return _DataCard(
          icon: Icons.description_outlined,
          title: documentLabels[type] ?? type,
          subtitle: widget.role == 'travel'
              ? '${profile['full_name'] ?? 'Jamaah'} · ${item['notes'] ?? 'Tanpa catatan'}'
              : item['notes'] as String? ?? 'Status dokumen Anda',
          status: status,
          trailing: widget.role == 'jamaah'
              ? (status == 'Belum Ada' || status == 'Ditolak'
                    ? IconButton(
                        tooltip: status == 'Ditolak'
                            ? 'Unggah perbaikan'
                            : 'Unggah dokumen',
                        icon: const Icon(Icons.upload_file_outlined),
                        onPressed: () => _uploadDocument(item),
                      )
                    : item['file_path'] == null
                    ? null
                    : IconButton(
                        tooltip: 'Buka dokumen',
                        icon: const Icon(Icons.open_in_new),
                        onPressed: () => _openPrivateFile(
                          'documents',
                          item['file_path'] as String,
                        ),
                      ))
              : status == 'Menunggu Verifikasi'
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Tinjau dokumen',
                      icon: const Icon(Icons.open_in_new),
                      onPressed: item['file_path'] == null
                          ? null
                          : () => _openPrivateFile(
                              'documents',
                              item['file_path'] as String,
                            ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Verifikasi dokumen',
                      onSelected: (value) => _reviewDocument(item, value),
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: 'Lengkap',
                          child: Text('Tandai terverifikasi'),
                        ),
                        PopupMenuItem(
                          value: 'Ditolak',
                          child: Text('Tolak dokumen'),
                        ),
                      ],
                    ),
                  ],
                )
              : null,
        );
      }).toList(),
    );
  }

  Widget _buildPayments(
    Map<String, dynamic> summary,
    List<Map<String, dynamic>> items,
    List<Map<String, dynamic>> terms,
  ) {
    if (widget.role == 'jamaah') {
      final remaining = _number(summary['sisa_tagihan']);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MetricGrid(
            values: [
              _Metric(
                'Sisa tagihan',
                _rupiah(remaining),
                Icons.account_balance_wallet_outlined,
              ),
              _Metric(
                'Terverifikasi',
                _rupiah(summary['total_terbayar']),
                Icons.verified_outlined,
              ),
              _Metric(
                'Menunggu verifikasi',
                _rupiah(summary['pending_verifikasi']),
                Icons.hourglass_top,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (remaining > 0)
            FilledButton.icon(
              onPressed: () => _showTransferDialog(remaining),
              icon: const Icon(Icons.upload_file),
              label: const Text('Ajukan pembayaran transfer'),
            ),
          const SizedBox(height: 16),
          if (terms.isNotEmpty) ...[
            const _SectionTitle('Jadwal cicilan'),
            ...terms.map(
              (term) => _DataCard(
                icon: Icons.event_available_outlined,
                title: term['title'] as String? ?? 'Termin',
                subtitle:
                    'Jatuh tempo ${_date(term['due_date'])} · Sisa ${_rupiah(term['remaining_amount'])}',
                status: _statusLabel(term['status']),
              ),
            ),
            const SizedBox(height: 10),
          ],
          const _SectionTitle('Riwayat pembayaran'),
          if (items.isEmpty)
            const _EmptyCard(message: 'Belum ada transaksi pembayaran.')
          else
            ...items.map(
              (payment) => _DataCard(
                icon: Icons.receipt_long_outlined,
                title: _rupiah(payment['amount']),
                subtitle:
                    '${payment['payment_method'] == 'transfer' ? 'Transfer' : 'Tunai'} · ${_date(payment['payment_date'])}'
                    '${payment['rejection_reason'] == null ? '' : '\nAlasan: ${payment['rejection_reason']}'}',
                status: _paymentStatus(payment['status']),
              ),
            ),
          const SizedBox(height: 10),
          const Text(
            'Tagihan hanya berkurang berdasarkan pembayaran berstatus verified. '
            'Unggah bukti transfer tidak berarti pembayaran lunas.',
            style: TextStyle(
              color: Color(0xff64746c),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        if (terms.isNotEmpty) ...[
          const _SectionTitle('Cicilan dan jatuh tempo'),
          ...terms.map(
            (term) => _DataCard(
              icon: Icons.event_available_outlined,
              title: term['title'] as String? ?? 'Termin',
              subtitle:
                  'Jatuh tempo ${_date(term['due_date'])} · Target ${_rupiah(term['amount'])}\n'
                  'Terverifikasi ${_rupiah(term['verified_amount'])} · Sisa ${_rupiah(term['remaining_amount'])}',
              status: _statusLabel(term['status']),
            ),
          ),
          const SizedBox(height: 10),
        ],
        const _SectionTitle('Transfer menunggu verifikasi'),
        if (items.isEmpty)
          const _EmptyCard(
            message: 'Tidak ada transfer yang menunggu verifikasi.',
          )
        else
          ...items.map((payment) {
            final jamaah = Map<String, dynamic>.from(
              payment['jamaah'] as Map? ?? const {},
            );
            final payer = Map<String, dynamic>.from(
              jamaah['profiles'] as Map? ?? const {},
            );
            return _DataCard(
              icon: Icons.payments_outlined,
              title: _rupiah(payment['amount']),
              subtitle:
                  '${payer['full_name'] ?? 'Jamaah'} · ${_date(payment['payment_date'])}\n'
                  '${payment['bank_name'] ?? 'Bank'} · Ref: ${payment['reference_number'] ?? '-'}',
              status: _paymentStatus(payment['status']),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Tinjau bukti transfer',
                    icon: const Icon(Icons.open_in_new),
                    onPressed: payment['proof_file_path'] == null
                        ? null
                        : () => _openPrivateFile(
                            'payment-proofs',
                            payment['proof_file_path'] as String,
                          ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Verifikasi pembayaran',
                    onSelected: (value) => _reviewPayment(payment, value),
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'verified',
                        child: Text('Verifikasi pembayaran'),
                      ),
                      PopupMenuItem(
                        value: 'rejected',
                        child: Text('Tolak pembayaran'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildItems(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return const _EmptyCard(message: 'Belum ada data yang tersedia.');
    }
    if (widget.section == 'Jadwal') {
      return Column(children: items.map(_scheduleCard).toList());
    }
    return Column(
      children: items.map((item) {
        if (widget.section == 'Notifikasi') {
          final isRead = item['is_read'] == true;
          return _DataCard(
            icon: isRead
                ? Icons.notifications_none
                : Icons.notifications_active_outlined,
            title: item['title'] as String? ?? 'Pemberitahuan',
            subtitle:
                '${item['message'] ?? ''}\n${_dateTime(item['created_at'])}',
            status: isRead ? 'Dibaca' : 'Baru',
            onTap: isRead
                ? null
                : () => _runAction(
                    () => widget.repository.markNotificationRead(
                      item['id'] as String,
                    ),
                    'Notifikasi ditandai dibaca.',
                  ),
          );
        }
        if (widget.section == 'Travel') {
          return _DataCard(
            icon: Icons.apartment_outlined,
            title: item['name'] as String? ?? 'Travel',
            subtitle:
                '${item['address'] ?? 'Alamat belum tersedia'}\n${item['phone'] ?? ''}',
            status: _statusLabel(item['verification_status']),
            onTap: () => _showTravelDetail(item),
          );
        }
        if (widget.section == 'Pengguna') {
          return _DataCard(
            icon: Icons.person_outline,
            title: item['full_name'] as String? ?? 'Pengguna',
            subtitle:
                '${_roleName(item['role'])} · ${item['phone'] ?? 'Nomor tidak tersedia'}',
            status: _roleName(item['role']),
          );
        }
        if (widget.section == 'Jamaah') {
          final profiles = Map<String, dynamic>.from(
            item['profiles'] as Map? ?? const {},
          );
          final package = Map<String, dynamic>.from(
            item['packages'] as Map? ?? const {},
          );
          return _DataCard(
            icon: Icons.person_outline,
            title: profiles['full_name'] as String? ?? 'Jamaah',
            subtitle:
                '${package['name'] ?? 'Paket belum dipilih'} · ${item['phone'] ?? '-'}',
            status: _statusLabel(item['status']),
          );
        }
        final price = item['price'];
        return _DataCard(
          icon: Icons.flight_outlined,
          title:
              item['name'] as String? ??
              item['activity'] as String? ??
              'Perjalanan',
          subtitle: widget.section == 'Paket'
              ? '${item['type'] ?? ''} · ${_rupiah(price)}\n'
                    'Berangkat ${_date(item['departure_date'])} · Pulang ${_date(item['return_date'])}\n'
                    'Kuota ${item['quota'] ?? 'Tidak dibatasi'} · Durasi ${item['duration'] ?? '-'} hari'
              : '${item['location'] ?? ''} · ${_date(item['date'])}',
          status: item['is_published'] == true
              ? 'Dipublikasikan'
              : item['is_published'] == false
              ? 'Belum dipublikasikan'
              : null,
        );
      }).toList(),
    );
  }

  Widget _scheduleCard(Map<String, dynamic> item) {
    final package = Map<String, dynamic>.from(
      item['packages'] as Map? ?? const {},
    );
    return _DataCard(
      icon: Icons.event_note_outlined,
      title: item['activity'] as String? ?? 'Agenda perjalanan',
      subtitle:
          '${_date(item['date'])} · ${item['time'] ?? ''}\n${item['location'] ?? ''}'
          '${package['name'] == null ? '' : '\n${package['name']}'}',
      status: null,
    );
  }

  Future<void> _uploadDocument(Map<String, dynamic> document) async {
    final type = document['document_type'] as String;
    final jamaahId = document['jamaah_id'] as String?;
    if (jamaahId == null) {
      _showMessage('Data jamaah belum tersedia.');
      return;
    }
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
      );
      if (result.isEmpty) return;
      final file = result.first;
      if ((file.lengthSync() ?? 0) > 10 * 1024 * 1024) {
        _showMessage('Ukuran dokumen maksimal 10 MB.');
        return;
      }
      final bytes = await file.readAsBytes();
      await _runAction(
        () => widget.repository.uploadDocument(
          jamaahId: jamaahId,
          documentType: type,
          fileName: file.name,
          bytes: bytes,
        ),
        'Dokumen diunggah dan menunggu verifikasi.',
      );
    } on Exception catch (error) {
      if (mounted) _showMessage('Berkas tidak dapat dibaca: $error');
    }
  }

  Future<void> _openPrivateFile(String bucket, String path) async {
    try {
      final url = await widget.repository.createPrivateFileUrl(bucket, path);
      if (!await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        throw StateError('Perangkat tidak dapat membuka berkas.');
      }
    } catch (error) {
      if (mounted) _showMessage('Berkas tidak dapat dibuka: $error');
    }
  }

  Future<void> _reviewDocument(
    Map<String, dynamic> document,
    String status,
  ) async {
    String notes = '';
    if (status == 'Ditolak') {
      final reason = await _askReason('Alasan penolakan dokumen');
      if (reason == null) return;
      notes = reason;
    } else {
      final confirmed = await _confirm(
        'Tandai dokumen ini sebagai terverifikasi?',
      );
      if (!confirmed) return;
    }
    await _runAction(
      () => widget.repository.verifyDocument(
        documentId: document['id'] as String,
        status: status,
        notes: notes,
      ),
      status == 'Lengkap' ? 'Dokumen diverifikasi.' : 'Dokumen ditolak.',
    );
  }

  Future<void> _reviewPayment(
    Map<String, dynamic> payment,
    String status,
  ) async {
    String reason = '';
    if (status == 'rejected') {
      final response = await _askReason('Alasan penolakan pembayaran');
      if (response == null) return;
      reason = response;
    } else if (!await _confirm(
      'Konfirmasi pembayaran ini setelah bukti diperiksa?',
    )) {
      return;
    }
    await _runAction(
      () => widget.repository.verifyPayment(
        paymentId: payment['id'] as String,
        status: status,
        reason: reason,
      ),
      status == 'verified'
          ? 'Pembayaran terverifikasi.'
          : 'Pembayaran ditolak.',
    );
  }

  Future<void> _showTransferDialog(num remaining) async {
    final amount = TextEditingController(text: remaining.toString());
    final bank = TextEditingController();
    final reference = TextEditingController();
    String type = 'full';
    PlatformFile? proof;
    Uint8List? proofBytes;
    String? formError;
    var saving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Ajukan pembayaran'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey(type),
                  initialValue: type,
                  decoration: const InputDecoration(
                    labelText: 'Jenis pembayaran',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'full', child: Text('Bayar penuh')),
                    DropdownMenuItem(
                      value: 'installment',
                      child: Text('Cicilan'),
                    ),
                  ],
                  onChanged: saving
                      ? null
                      : (value) => setDialogState(() {
                          type = value ?? 'full';
                          if (type == 'full') {
                            amount.text = remaining.toString();
                          }
                        }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amount,
                  enabled: type != 'full',
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Nominal (Rp)',
                    helperText: type == 'full' ? 'Sisa tagihan saat ini' : null,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bank,
                  decoration: const InputDecoration(
                    labelText: 'Nama bank pengirim',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reference,
                  decoration: const InputDecoration(
                    labelText: 'Nomor referensi transfer',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          try {
                            final selected = await FilePicker.pickFile(
                              type: FileType.custom,
                              allowedExtensions: const [
                                'jpg',
                                'jpeg',
                                'png',
                                'pdf',
                              ],
                            );
                            if (selected != null) {
                              if ((selected.lengthSync() ?? 0) >
                                  5 * 1024 * 1024) {
                                setDialogState(
                                  () => formError =
                                      'Ukuran bukti pembayaran maksimal 5 MB.',
                                );
                                return;
                              }
                              final selectedBytes = await selected
                                  .readAsBytes();
                              if (!dialogContext.mounted) return;
                              setDialogState(() {
                                proof = selected;
                                proofBytes = selectedBytes;
                                formError = null;
                              });
                            }
                          } on Exception catch (error) {
                            if (dialogContext.mounted) {
                              setDialogState(
                                () => formError =
                                    'Bukti tidak dapat dibaca: $error',
                              );
                            }
                          }
                        },
                  icon: const Icon(Icons.attach_file),
                  label: Text(
                    proof?.name ?? 'Pilih bukti transfer (maks. 5 MB)',
                  ),
                ),
                if (formError case final formErrorMessage?)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formErrorMessage,
                      style: const TextStyle(color: Color(0xffb42318)),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final amountValue = num.tryParse(amount.text.trim());
                      if (amountValue == null) {
                        setDialogState(
                          () => formError = 'Nominal pembayaran tidak valid.',
                        );
                        return;
                      }
                      final error = InputValidation.transferAmount(
                        '$amountValue',
                        remaining,
                      );
                      if (error != null ||
                          bank.text.trim().isEmpty ||
                          reference.text.trim().isEmpty ||
                          proof == null ||
                          proofBytes == null) {
                        setDialogState(() {
                          formError = error ?? 'Nama bank, referensi, dan bukti transfer wajib dilengkapi.';
                        });
                        return;
                      }
                      if (type == 'full' && amountValue != remaining) {
                        setDialogState(
                          () => formError =
                              'Bayar penuh harus sama dengan sisa tagihan.',
                        );
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        formError = null;
                      });
                      try {
                        final jamaah = await widget.repository.jamaahForProfile(
                          widget.profile['id'] as String,
                        );
                        final jamaahId = jamaah?['id'] as String?;
                        if (jamaahId == null) {
                          throw StateError('Data jamaah belum tersedia.');
                        }
                        await widget.repository.submitTransfer(
                          jamaahId: jamaahId,
                          remaining: remaining,
                          amount: amountValue,
                          paymentType: type,
                          bankName: bank.text,
                          referenceNumber: reference.text,
                          fileName: proof!.name,
                          bytes: proofBytes!,
                        );
                        if (!mounted || !dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Pengajuan tersimpan, menunggu verifikasi Travel.',
                            ),
                          ),
                        );
                        _reload();
                      } catch (error) {
                        if (dialogContext.mounted) {
                          setDialogState(() {
                            saving = false;
                            formError = 'Gagal mengirim pengajuan: $error';
                          });
                        }
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Kirim'),
            ),
          ],
        ),
      ),
    );
    amount.dispose();
    bank.dispose();
    reference.dispose();
  }

  Future<String?> _askReason(String title) async {
    final controller = TextEditingController();
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Catatan wajib diisi',
                ),
              ),
              if (error case final errorMessage?)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      errorMessage,
                      style: const TextStyle(color: Color(0xffb42318)),
                    ),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                final validation = InputValidation.rejectionReason(
                  controller.text,
                );
                if (validation != null) {
                  setDialogState(() => error = validation);
                  return;
                }
                Navigator.pop(dialogContext, controller.text.trim());
              },
              child: const Text('Lanjutkan'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<bool> _confirm(String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Konfirmasi'),
            ),
          ],
        ),
      ) ??
      false;

  void _showTravelDetail(Map<String, dynamic> travel) {
    final summaryFuture = widget.repository.loadTravelOperationalSummary(
      travel['id'] as String,
    );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => FutureBuilder<Map<String, dynamic>>(
        future: summaryFuture,
        builder: (context, snapshot) {
          final summary = snapshot.data ?? const <String, dynamic>{};
          final content = snapshot.hasError
              ? Text('Ringkasan operasional gagal dimuat: ${snapshot.error}')
              : snapshot.connectionState == ConnectionState.waiting
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status: ${_statusLabel(travel['verification_status'])}',
                    ),
                    Text('Alamat: ${travel['address'] ?? '-'}'),
                    Text('Telepon: ${travel['phone'] ?? '-'}'),
                    Text('Email: ${travel['email'] ?? '-'}'),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _SmallMetric('Jamaah', '${summary['jamaah'] ?? 0}'),
                        _SmallMetric('Paket', '${summary['packages'] ?? 0}'),
                        _SmallMetric(
                          'Dokumen menunggu',
                          '${summary['pending_documents'] ?? 0}',
                        ),
                        _SmallMetric(
                          'Transfer menunggu',
                          '${summary['pending_payments'] ?? 0}',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Tindakan pengelolaan dan perubahan status Travel tidak tersedia pada aplikasi mobile.',
                      style: TextStyle(color: Color(0xff64746c), fontSize: 12),
                    ),
                  ],
                );
          return Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  travel['name'] as String? ?? 'Detail Travel',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                  ),
                ),
                const SizedBox(height: 14),
                content,
              ],
            ),
          );
        },
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SmallMetric extends StatelessWidget {
  const _SmallMetric(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: AppTheme.green.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    ),
  );
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(subtitle, style: const TextStyle(color: Color(0xff64746c))),
            ],
          ),
        ),
        ...[trailing].whereType<Widget>(),
      ],
    );
  }
}

class _Metric {
  const _Metric(this.label, this.value, this.icon);

  final String label;
  final String value;
  final IconData icon;
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.values});

  final List<_Metric> values;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width > 620 ? 3 : 2;
    return GridView.count(
      crossAxisCount: columns,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: width > 620 ? 2.2 : 1.55,
      children: values.map((metric) {
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(metric.icon, color: AppTheme.green, size: 21),
                const Spacer(),
                Text(
                  metric.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  metric.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xff64746c),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _DataCard extends StatelessWidget {
  const _DataCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.status,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? status;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        leading: CircleAvatar(
          backgroundColor: AppTheme.green.withValues(alpha: 0.1),
          child: Icon(icon, color: AppTheme.green, size: 21),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(subtitle, maxLines: 4, overflow: TextOverflow.ellipsis),
        ),
        trailing:
            trailing ?? (status == null ? null : _StatusPill(status: status!)),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            CircleAvatar(
              radius: 25,
              backgroundColor: AppTheme.green.withValues(alpha: 0.1),
              child: Icon(icon, color: AppTheme.green),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Color(0xff64746c)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status.toLowerCase()) {
      'lengkap' ||
      'verified' ||
      'terverifikasi' ||
      'dibaca' => const Color(0xff087f5b),
      'ditolak' || 'rejected' || 'suspended' => const Color(0xffb42318),
      'menunggu verifikasi' || 'pending' || 'baru' => const Color(0xffa15c00),
      _ => const Color(0xff64746c),
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 132),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        textAlign: TextAlign.center,
        maxLines: 2,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
    ),
  );
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(message, textAlign: TextAlign.center)),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xfffff8e6),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xfff3e2ad)),
    ),
    child: Text(message, style: const TextStyle(height: 1.4)),
  );
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: AppTheme.green),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          if (action case final actionWidget?) ...[
            const SizedBox(height: 12),
            actionWidget,
          ],
        ],
      ),
    ),
  );
}

List<Map<String, dynamic>> _rows(dynamic value) {
  if (value is! List) return const [];
  return value.map((row) => Map<String, dynamic>.from(row as Map)).toList();
}

num _number(dynamic value) =>
    value is num ? value : num.tryParse('$value') ?? 0;

String _rupiah(dynamic value) {
  final number = _number(value).round();
  final digits = number.toString();
  final formatted = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => '.',
  );
  return 'Rp $formatted';
}

String _date(dynamic value) {
  if (value == null) return 'Belum ditentukan';
  final parsed = DateTime.tryParse('$value');
  if (parsed == null) return '$value';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
}

String _dateTime(dynamic value) {
  if (value == null) return '';
  final parsed = DateTime.tryParse('$value')?.toLocal();
  if (parsed == null) return '$value';
  return '${_date(parsed)} · ${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
}

String _paymentStatus(dynamic value) => switch (value) {
  'pending' => 'Menunggu verifikasi',
  'verified' => 'Terverifikasi',
  'rejected' => 'Ditolak',
  _ => _statusLabel(value),
};

String _roleName(dynamic role) => switch (role) {
  'platform_admin' => 'Admin Platform',
  'travel' => 'Travel',
  'jamaah' => 'Jamaah',
  _ => 'Role belum tersedia',
};

String _statusLabel(dynamic status) => status?.toString().isNotEmpty == true
    ? status.toString()
    : 'Belum tersedia';
