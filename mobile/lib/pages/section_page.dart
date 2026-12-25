import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/error_message.dart';
import '../core/theme/app_theme.dart';
import '../core/validation/input_validation.dart';
import '../core/validation/management_payload.dart';
import '../core/validation/travel_payload.dart';
import '../data/repositories/safar_repository.dart';
import 'booking_sheet.dart';
import 'cash_payment_sheet.dart';
import 'installment_terms_sheet.dart';
import 'management_sheets.dart';
import 'profile_editor_sheet.dart';
import 'transfer_payment_dialog.dart';
import 'travel_profile_section.dart';

class SectionPage extends StatefulWidget {
  const SectionPage({
    required this.role,
    required this.profile,
    required this.section,
    required this.repository,
    this.onProfileUpdated,
    this.onNotificationsChanged,
    super.key,
  });

  final String role;
  final Map<String, dynamic> profile;
  final String section;
  final SafarRepository repository;
  final Future<void> Function()? onProfileUpdated;
  final VoidCallback? onNotificationsChanged;

  @override
  State<SectionPage> createState() => _SectionPageState();
}

class _SectionPageState extends State<SectionPage> {
  late Future<Map<String, dynamic>> _data;
  String _accountSearch = '';
  String _accountStatus = 'all';
  String _paymentSearch = '';
  String _paymentFilterStatus = 'all';
  String _marketSearch = '';
  String _selectedMarketTravelId = '';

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
      if (widget.section == 'Notifikasi') {
        widget.onNotificationsChanged?.call();
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Aksi gagal: ${friendlyError(error)}'),
          backgroundColor: AppTheme.danger,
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
            message: friendlyError(snapshot.error!),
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
        final hasUnreadNotifications =
            widget.section == 'Notifikasi' &&
            items.any((item) => item['is_read'] != true);

        return RefreshIndicator(
          onRefresh: () async => _reload(),
          color: Theme.of(context).colorScheme.primary,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _PageHeading(
                title: _heading,
                subtitle: _subtitle,
                trailing: hasUnreadNotifications
                    ? TextButton.icon(
                        onPressed: () => _runAction(
                          widget.repository.markAllNotificationsRead,
                          'Semua notifikasi ditandai dibaca.',
                        ),
                        icon: const Icon(Icons.done_all_rounded, size: 16),
                        label: const Text('Semua dibaca'),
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
                widget.role == 'travel'
                    ? TravelProfileSection(
                        repository: widget.repository,
                        profileId: widget.profile['id'] as String,
                        travel: items.isEmpty ? null : items.first,
                        licenses: _rows(data['licenses']),
                        onChanged: _reload,
                      )
                    : _buildProfile(summary, items)
              else if (widget.section == 'Paket')
                _buildPackages(data, items)
              else if (widget.section == 'Dokumen')
                _buildDocuments(items)
              else if (widget.section == 'Tagihan' ||
                  widget.section == 'Pembayaran')
                _buildPayments(
                  summary,
                  items,
                  _rows(data['terms']),
                  _rows(data['billing']),
                )
              else if (widget.section == 'Pengguna' &&
                  widget.role == 'platform_admin')
                _buildTravelAccounts(items)
              else if (widget.section == 'Jadwal' &&
                  widget.role == 'travel')
                _buildTravelSchedules(data, items)
              else if (widget.section == 'Jamaah' &&
                  widget.role == 'travel')
                _buildJamaahManagement(data, items)
              else if (widget.section == 'Notifikasi')
                _buildNotifications(items)
              else
                _buildItems(items),
            ],
          ),
        );
      },
    );
  }

  String get _heading => switch (widget.section) {
    'Beranda' => switch (widget.role) {
      'travel' => 'Dashboard Travel',
      'platform_admin' => 'Ringkasan SAFAR',
      _ => 'Assalamu’alaikum',
    },
    'Profil' => widget.role == 'travel'
        ? 'Profil & Verifikasi Travel'
        : 'Profil Saya',
    'Jamaah' => 'Manajemen Data Jamaah',
    'Paket' => switch (widget.role) {
      'travel' => 'Manajemen Paket Perjalanan',
      'platform_admin' => 'Pengawasan Paket',
      _ => 'Paket Perjalanan',
    },
    'Dokumen' => widget.role == 'jamaah'
        ? 'Dokumen Persyaratan Ibadah'
        : 'Verifikasi Dokumen Jamaah',
    'Tagihan' || 'Pembayaran' => switch (widget.role) {
      'jamaah' => 'Rincian Pembayaran & Tagihan',
      'travel' => 'Riwayat Transaksi Keuangan',
      _ => 'Verifikasi Pembayaran Transfer Bank',
    },
    'Jadwal' => widget.role == 'travel'
        ? 'Jadwal & Agenda Perjalanan'
        : 'Jadwal & Agenda Perjalanan Ibadah',
    'Notifikasi' => 'Notifikasi',
    'Travel' => 'Manajemen Travel',
    'Pengguna' => 'Akun Travel',
    _ => 'SAFAR',
  };

  String get _subtitle => switch (widget.section) {
    'Beranda' => switch (widget.role) {
      'travel' =>
        'Pusat pemantauan administrasi jamaah, status dokumen, verifikasi pembayaran, dan keberangkatan.',
      'platform_admin' =>
        'Pantau operasional Travel, pengguna, paket, dan tindak lanjut verifikasi.',
      _ =>
        'Pantau persiapan ibadah Anda: tagihan, dokumen, dan agenda perjalanan.',
    },
    'Paket' => switch (widget.role) {
      'jamaah' =>
        'Pilih Travel terverifikasi, buka katalog paketnya, dan pantau pesanan Anda.',
      'travel' =>
        'Kelola katalog paket haji dan umroh, nominal tagihan, kuota, dan durasi.',
      'platform_admin' =>
        'Pantau informasi paket dan status publikasi yang tersimpan di platform.',
      _ => 'Informasi paket perjalanan.',
    },
    'Profil' => switch (widget.role) {
      'jamaah' =>
        'Kelola informasi akun Anda. Data kependudukan diminta saat memesan paket.',
      'travel' =>
        'Kelola informasi biro perjalanan, unggah izin PPIU/PIHK, dan ajukan '
            'verifikasi ke Kemenhaj/Kemenag melalui SAFAR.',
      _ => 'Informasi akun dan profil Travel Anda.',
    },
    'Dokumen' => widget.role == 'jamaah'
        ? 'Pantau kelengkapan berkas fisik dan digital persyaratan pendaftaran haji/umroh Anda.'
        : 'Periksa dokumen jamaah yang menunggu verifikasi.',
    'Tagihan' || 'Pembayaran' => switch (widget.role) {
      'jamaah' =>
        'Transparansi informasi pelunasan paket haji/umroh Anda secara real-time.',
      'travel' =>
        'Catatan seluruh pembayaran paket haji dan umroh baik melalui transfer '
            'bank maupun tunai (cash).',
      _ =>
        'Tinjau bukti struk transfer yang diajukan oleh jamaah sebelum diakui '
            'sebagai pembayaran sah.',
    },
    'Jadwal' => widget.role == 'travel'
        ? 'Kelola rangkaian jadwal harian, manasik, dan rute perjalanan ibadah untuk setiap paket haji/umroh.'
        : 'Rangkaian itinerary harian perjalanan ibadah khusus untuk paket yang Anda ikuti.',
    'Notifikasi' => 'Pemberitahuan terkait akun dan perjalanan Anda.',
    'Jamaah' =>
      'Kelola jamaah Travel ini, tinjau dokumen terverifikasi, dan pantau kesiapan keberangkatan.',
    'Travel' =>
      'Tinjau data biro perjalanan, pantau jumlah jamaah terdaftar, dan tindak lanjuti status verifikasi.',
    'Pengguna' =>
      'Direktori Akun: Kelola akun biro perjalanan. Untuk melihat jamaah, buka '
          'detail Travel dalam mode hanya baca.',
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
                ? 'Belum ada paket terdaftar. Buka tab Paket untuk menjelajahi katalog Travel terverifikasi.'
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
            style: TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.4),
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InfoCard(
          title: summary['full_name'] as String? ?? 'Nama belum tersedia',
          subtitle:
              '${_roleName(summary['role'])}\n${summary['phone'] ?? 'Nomor telepon belum tersedia'}',
          icon: Icons.person_outline,
        ),
        if (widget.role == 'jamaah') ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _openProfileEditor(summary, extra),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Edit Profil'),
          ),
        ],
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
        if (widget.role == 'jamaah')
          const _Notice(
            message:
                'Nama lengkap dan nomor telepon dapat diperbarui melalui tombol '
                'Edit Profil. NIK, status jamaah, dan paket terdaftar tidak '
                'dapat diubah dari menu profil.',
          )
        else
          const _Notice(
            message:
                'Pengelolaan profil Travel dan Admin dilakukan melalui portal '
                'web SAFAR.',
          ),
      ],
    );
  }

  Widget _buildPackages(
    Map<String, dynamic> data,
    List<Map<String, dynamic>> items,
  ) {
    if (widget.role == 'travel') return _buildTravelPackages(items);
    if (widget.role == 'platform_admin') {
      return _buildPlatformPackages(items);
    }
    if (widget.role != 'jamaah') return _buildItems(items);

    final own = Map<String, dynamic>.from(
      data['own_package'] as Map? ?? const {},
    );
    final orders = _rows(data['orders']);
    final ordersNotice = data['orders_notice'] as String?;
    final travels = [..._rows(data['travels'])]
      ..sort((a, b) => _textOf(a['name']).compareTo(_textOf(b['name'])));
    final hasMarketplace = travels.isNotEmpty;
    Map<String, dynamic>? selectedTravel;
    if (hasMarketplace && _selectedMarketTravelId.isNotEmpty) {
      for (final travel in travels) {
        if ('${travel['id'] ?? ''}' == _selectedMarketTravelId) {
          selectedTravel = travel;
          break;
        }
      }
    }

    final ordersSection = <Widget>[
      if (orders.isNotEmpty) ...[
        const SizedBox(height: 18),
        const _SectionTitle('Pesanan saya'),
        ...orders.map(_orderCard),
      ],
      if (ordersNotice != null) ...[
        const SizedBox(height: 8),
        _Notice(message: ordersNotice),
      ],
    ];

    if (hasMarketplace) {
      if (selectedTravel == null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (own.isNotEmpty) ...[
              const _SectionTitle('Paket saya'),
              _PackageCard(package: own, mine: true),
              const SizedBox(height: 18),
            ] else ...[
              const _InfoCard(
                title: 'Belum ada paket terpilih',
                subtitle:
                    'Pilih Travel terverifikasi di bawah ini, lalu buka katalog '
                    'paket Travel tersebut untuk mengajukan pendaftaran langsung '
                    'dari aplikasi. Travel akan meninjau permintaan Anda.',
                icon: Icons.travel_explore_rounded,
              ),
              const SizedBox(height: 18),
            ],
            _buildMarketplaceTravels(travels),
            ...ordersSection,
            const SizedBox(height: 10),
            const Text(
              'Hanya Travel terverifikasi dengan izin valid yang ditampilkan. '
              'Pilih Travel untuk membuka katalog paket yang sudah disetujui '
              'dan dipublikasikan. Booking request belum mengunci kursi sampai '
              'diterima oleh Travel.',
              style: TextStyle(
                color: AppTheme.muted,
                fontSize: 11.5,
                height: 1.45,
              ),
            ),
          ],
        );
      }

      final visiblePackages = packagesForTravel(
        items,
        _selectedMarketTravelId,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTravelStorefront(selectedTravel, visiblePackages),
          const SizedBox(height: 10),
          const Text(
            'Hanya paket dari Travel terverifikasi dengan izin valid dan sudah '
            'disetujui yang ditampilkan. Booking request belum mengunci kursi '
            'sampai diterima oleh Travel.',
            style: TextStyle(
              color: AppTheme.muted,
              fontSize: 11.5,
              height: 1.45,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (own.isNotEmpty) ...[
          const _SectionTitle('Paket saya'),
          _PackageCard(package: own, mine: true),
          const SizedBox(height: 10),
        ] else ...[
          const _InfoCard(
            title: 'Belum ada paket terpilih',
            subtitle:
                'Pilih paket dari Travel terverifikasi di bawah ini lalu '
                'ajukan pendaftaran langsung dari aplikasi. Travel akan '
                'meninjau permintaan Anda.',
            icon: Icons.travel_explore_rounded,
          ),
          const SizedBox(height: 18),
        ],
        const _SectionTitle('Jelajahi paket'),
        if (items.isEmpty)
          const _EmptyCard(message: 'Belum ada paket yang tayang saat ini.')
        else
          ...items.map(
            (item) => _PackageCard(
              package: item,
              onBook: () => _openBookingSheet(item),
            ),
          ),
        ...ordersSection,
        const SizedBox(height: 10),
        const Text(
          'Hanya paket dari Travel terverifikasi dengan izin valid dan sudah '
          'disetujui yang ditampilkan. Booking request belum mengunci kursi '
          'sampai diterima oleh Travel.',
          style: TextStyle(color: AppTheme.muted, fontSize: 11.5, height: 1.45),
        ),
      ],
    );
  }

  Widget _buildTravelStorefront(
    Map<String, dynamic> travel,
    List<Map<String, dynamic>> packages,
  ) {
    final accent = Theme.of(context).colorScheme.primary;
    final id = '${travel['id'] ?? ''}';
    final description = travel['description']?.toString().trim() ?? '';
    final address = travel['address']?.toString().trim() ?? '';
    final ppiu = travel['ppiu_number']?.toString().trim() ?? '';
    final pihk = travel['pihk_number']?.toString().trim() ?? '';
    final packageCount = _number(travel['published_package_count']).round();
    final rating = _number(travel['average_rating']);
    final reviewCount = _number(travel['review_count']).round();
    final logoPath = travel['logo_path']?.toString().trim() ?? '';
    final logoUrl = logoPath.isEmpty
        ? null
        : widget.repository.travelLogoUrl(logoPath);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('marketplace-back-to-travels'),
            onPressed: () => setState(() {
              _selectedMarketTravelId = '';
              _marketSearch = '';
            }),
            icon: const Icon(Icons.arrow_back_rounded, size: 16),
            label: const Text('Kembali ke daftar Travel'),
          ),
        ),
        Container(
          key: ValueKey('marketplace-selected-travel-$id'),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.green.withValues(alpha: 0.45)),
            boxShadow: AppTheme.softShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: logoUrl == null
                        ? Container(
                            width: 48,
                            height: 48,
                            color: accent.withValues(alpha: 0.1),
                            child: Icon(
                              Icons.apartment_rounded,
                              color: accent,
                              size: 22,
                            ),
                          )
                        : Image.network(
                            logoUrl,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: 48,
                              height: 48,
                              color: AppTheme.canvas,
                              child: const Icon(
                                Icons.apartment_rounded,
                                color: AppTheme.muted,
                                size: 22,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          travel['name']?.toString() ?? 'Travel',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15.5,
                            color: AppTheme.ink,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            const _PackageTag(
                              label: 'Travel Terverifikasi',
                              color: AppTheme.green,
                            ),
                            _PackageTag(
                              label: '$packageCount paket',
                              color: accent,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                description.isEmpty
                    ? 'Deskripsi Travel belum tersedia.'
                    : description,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.secondaryInk,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.place_outlined,
                    size: 14,
                    color: AppTheme.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      address.isEmpty ? 'Alamat belum tersedia' : address,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.secondaryInk,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
              if (ppiu.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.verified_outlined,
                        size: 14,
                        color: AppTheme.muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'PPIU: $ppiu',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.secondaryInk,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (pihk.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.verified_outlined,
                        size: 14,
                        color: AppTheme.muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'PIHK: $pihk',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.secondaryInk,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (rating > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: AppTheme.muted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${rating.toStringAsFixed(1)} ($reviewCount ulasan)',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _SectionTitle('Paket dari ${travel['name'] ?? 'Travel'}'),
        if (packages.isEmpty)
          const _EmptyCard(
            title: 'Belum Ada Paket Tersedia',
            message:
                'Travel ini belum menerbitkan paket yang disetujui dan '
                'dipublikasikan.',
          )
        else
          ...packages.map(
            (item) => _PackageCard(
              package: item,
              onBook: () => _openBookingSheet(item),
            ),
          ),
      ],
    );
  }

  Widget _buildMarketplaceTravels(List<Map<String, dynamic>> travels) {
    final filtered = filterPublicTravels(travels, _marketSearch);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('Marketplace Travel Haji & Umrah'),
        const Text(
          'Pilih Travel terverifikasi terlebih dahulu, lalu lihat paket yang '
          'tersedia di halaman Travel tersebut.',
          style: TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.45),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('marketplace-travel-search'),
          onChanged: (value) {
            setState(() {
              _marketSearch = value;
              if (_selectedMarketTravelId.isNotEmpty &&
                  !filterPublicTravels(travels, value).any(
                    (travel) =>
                        '${travel['id'] ?? ''}' == _selectedMarketTravelId,
                  )) {
                _selectedMarketTravelId = '';
              }
            });
          },
          decoration: const InputDecoration(
            hintText: 'Cari nama Travel, alamat, atau nomor izin...',
            prefixIcon: Icon(Icons.search_rounded, size: 20),
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const _EmptyCard(
            title: 'Tidak Ada Travel yang Cocok',
            message: 'Ubah kata kunci pencarian untuk melihat Travel lainnya.',
          )
        else
          ...filtered.map(_marketplaceTravelCard),
      ],
    );
  }

  Widget _marketplaceTravelCard(Map<String, dynamic> travel) {
    final accent = Theme.of(context).colorScheme.primary;
    final id = '${travel['id'] ?? ''}';
    final selected = id.isNotEmpty && id == _selectedMarketTravelId;
    final description = travel['description']?.toString().trim() ?? '';
    final address = travel['address']?.toString().trim() ?? '';
    final ppiu = travel['ppiu_number']?.toString().trim() ?? '';
    final pihk = travel['pihk_number']?.toString().trim() ?? '';
    final permit = ppiu.isNotEmpty
        ? 'PPIU: $ppiu'
        : pihk.isNotEmpty
        ? 'PIHK: $pihk'
        : 'Belum tersedia';
    final packageCount = _number(travel['published_package_count']).round();
    final rating = _number(travel['average_rating']);
    final reviewCount = _number(travel['review_count']).round();
    final logoPath = travel['logo_path']?.toString().trim() ?? '';
    final logoUrl = logoPath.isEmpty
        ? null
        : widget.repository.travelLogoUrl(logoPath);

    Widget infoLine(IconData icon, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: AppTheme.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.secondaryInk,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? AppTheme.green : AppTheme.border,
          width: selected ? 1.6 : 1,
        ),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: logoUrl == null
                    ? Container(
                        width: 48,
                        height: 48,
                        color: accent.withValues(alpha: 0.1),
                        child: Icon(
                          Icons.apartment_rounded,
                          color: accent,
                          size: 22,
                        ),
                      )
                    : Image.network(
                        logoUrl,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 48,
                          height: 48,
                          color: AppTheme.canvas,
                          child: const Icon(
                            Icons.apartment_rounded,
                            color: AppTheme.muted,
                            size: 22,
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      travel['name']?.toString() ?? 'Travel',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: AppTheme.ink,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        const _PackageTag(
                          label: 'Travel Terverifikasi',
                          color: AppTheme.green,
                        ),
                        _PackageTag(
                          label: '$packageCount paket',
                          color: accent,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description.isEmpty
                ? 'Deskripsi Travel belum tersedia.'
                : description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.secondaryInk,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          infoLine(
            Icons.place_outlined,
            address.isEmpty ? 'Alamat belum tersedia' : address,
          ),
          infoLine(Icons.verified_outlined, permit),
          if (rating > 0)
            infoLine(
              Icons.star_rounded,
              '${rating.toStringAsFixed(1)} ($reviewCount ulasan)',
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: ValueKey('marketplace-view-packages-$id'),
            onPressed: id.isEmpty
                ? null
                : () => setState(() => _selectedMarketTravelId = id),
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.flight_takeoff_rounded, size: 17),
            label: const Text('Lihat Paket Travel'),
          ),
        ],
      ),
    );
  }

  Widget _orderCard(Map<String, dynamic> order) {
    final package = Map<String, dynamic>.from(
      order['packages'] as Map? ?? const {},
    );
    final travel = Map<String, dynamic>.from(
      order['travels'] as Map? ?? const {},
    );
    final rejection = order['rejection_reason']?.toString().trim();
    final subtitle = [
      'No. ${order['order_number'] ?? '-'} · ${order['traveler_count'] ?? 1} jamaah · '
          'Total ${_rupiah(order['total_amount'])}',
      if (travel['name'] != null) 'Travel: ${travel['name']}',
      if (package['departure_date'] != null)
        'Berangkat ${_date(package['departure_date'])}',
      if (rejection != null && rejection.isNotEmpty) 'Alasan: $rejection',
    ].join('\n');
    return _DataCard(
      icon: Icons.receipt_long_outlined,
      title: package['name'] as String? ?? 'Paket perjalanan',
      subtitle: subtitle,
      status: _orderStatusLabel(order['status']),
    );
  }

  Widget _buildTravelPackages(List<Map<String, dynamic>> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: _SectionTitle('Paket Travel')),
            FilledButton.icon(
              onPressed: () => _openPackageEditor(),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Tambah paket'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const _Notice(
          message:
              'Paket baru berstatus moderasi draft dan belum tampil di katalog '
              'publik. Publikasi diatur Platform Admin setelah Travel '
              'terverifikasi dan izin valid.',
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const _EmptyCard(
            message: 'Belum ada paket. Tambahkan paket perjalanan pertama Anda.',
          )
        else
          ...items.map(_travelPackageCard),
        const SizedBox(height: 8),
        const Text(
          'Ketuk kartu paket untuk mengubah data. Penghapusan paket ditolak '
          'bila masih ada jamaah atau jadwal terkait.',
          style: TextStyle(color: AppTheme.muted, fontSize: 11.5, height: 1.45),
        ),
      ],
    );
  }

  Widget _travelPackageCard(Map<String, dynamic> package) {
    final isPublished = package['is_published'] == true;
    final moderation = package['moderation_status']?.toString();
    final quota = package['quota'];
    final subtitle =
        '${package['type'] ?? 'Paket'} · ${_rupiah(package['price'])}\n'
        'Berangkat ${_date(package['departure_date'])} · Pulang ${_date(package['return_date'])}\n'
        'Kuota ${quota ?? 'Tidak dibatasi'} · Durasi ${package['duration'] ?? '-'} hari'
        '${moderation == null || moderation.isEmpty ? '' : '\nModerasi: $moderation'}';
    return _DataCard(
      icon: Icons.flight_outlined,
      title: package['name'] as String? ?? 'Paket perjalanan',
      subtitle: subtitle,
      status: isPublished ? 'Dipublikasikan' : 'Belum dipublikasikan',
      onTap: () => _openPackageEditor(package),
      trailing: IconButton(
        tooltip: 'Hapus paket',
        onPressed: () => _deletePackage(package),
        icon: const Icon(Icons.delete_outline_rounded, size: 20),
      ),
    );
  }

  Widget _buildPlatformPackages(List<Map<String, dynamic>> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('Moderasi paket'),
        const _Notice(
          message:
              'Platform Admin memoderasi status publikasi paket. Paket hanya '
              'tampil di katalog publik bila sudah approved, dipublikasikan, '
              'Travel verified, dan izin valid.',
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const _EmptyCard(message: 'Belum ada paket untuk dimoderasi.')
        else
          ...items.map(_platformPackageCard),
      ],
    );
  }

  Widget _platformPackageCard(Map<String, dynamic> package) {
    final travel = _asMap(package['travel']);
    final isPublished = package['is_published'] == true;
    final subtitle =
        '${travel['name'] ?? 'Travel tidak tersedia'} · ${package['type'] ?? '-'}\n'
        '${_rupiah(package['price'])} · Berangkat ${_date(package['departure_date'])} · Pulang ${_date(package['return_date'])}\n'
        'Kuota ${package['quota'] ?? '-'} · Moderasi: ${package['moderation_status'] ?? '-'} · '
        'Travel: ${travel['verification_status'] ?? '-'}';
    return _DataCard(
      icon: Icons.inventory_2_outlined,
      title: package['name'] as String? ?? 'Paket perjalanan',
      subtitle: subtitle,
      status: isPublished ? 'Dipublikasikan' : 'Belum dipublikasikan',
      trailing: TextButton(
        onPressed: () => _togglePackagePublication(package),
        child: Text(isPublished ? 'Sembunyikan' : 'Publikasikan'),
      ),
    );
  }

  Widget _buildTravelSchedules(
    Map<String, dynamic> data,
    List<Map<String, dynamic>> items,
  ) {
    final packages = _rows(data['packages']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: _SectionTitle('Jadwal kegiatan')),
            FilledButton.icon(
              onPressed: packages.isEmpty
                  ? null
                  : () => _openScheduleEditor(packages),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Tambah jadwal'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (packages.isEmpty) ...[
          const _Notice(
            message:
                'Buat paket perjalanan terlebih dahulu sebelum menambahkan jadwal.',
          ),
          const SizedBox(height: 12),
        ],
        if (items.isEmpty)
          const _EmptyCard(message: 'Belum ada jadwal kegiatan.')
        else
          ...items.map((item) => _travelScheduleCard(item, packages)),
      ],
    );
  }

  Widget _travelScheduleCard(
    Map<String, dynamic> item,
    List<Map<String, dynamic>> packages,
  ) {
    final package = _asMap(item['packages']);
    final description = item['description']?.toString().trim();
    final subtitle =
        '${_date(item['date'])} · ${_timeLabel(item['time'])}\n'
        '${package['name'] ?? 'Paket'} · ${item['location'] ?? '-'}'
        '${description == null || description.isEmpty ? '' : '\n$description'}';
    return _DataCard(
      icon: Icons.event_note_outlined,
      title: item['activity'] as String? ?? 'Agenda perjalanan',
      subtitle: subtitle,
      onTap: () => _openScheduleEditor(packages, schedule: item),
      trailing: IconButton(
        tooltip: 'Hapus jadwal',
        onPressed: () => _deleteSchedule(item),
        icon: const Icon(Icons.delete_outline_rounded, size: 20),
      ),
    );
  }

  Widget _buildJamaahManagement(
    Map<String, dynamic> data,
    List<Map<String, dynamic>> items,
  ) {
    final packages = _rows(data['packages']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle('Jamaah terdaftar'),
        const _Notice(
          message:
              'Kelola data administratif, paket, dan status jamaah terdaftar. '
              'Penambahan akun jamaah baru dilakukan melalui portal web SAFAR.',
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const _EmptyCard(message: 'Belum ada jamaah terdaftar.')
        else
          ...items.map((item) => _jamaahManagementCard(item, packages)),
      ],
    );
  }

  Widget _jamaahManagementCard(
    Map<String, dynamic> jamaah,
    List<Map<String, dynamic>> packages,
  ) {
    final profiles = _asMap(jamaah['profiles']);
    final package = _asMap(jamaah['packages']);
    final subtitle =
        'NIK ${jamaah['nik'] ?? '-'} · ${jamaah['phone'] ?? '-'}\n'
        '${package['name'] ?? 'Paket belum dipilih'} · ${_date(package['departure_date'])}';
    return _DataCard(
      icon: Icons.person_outline,
      title: profiles['full_name'] as String? ?? 'Jamaah',
      subtitle: subtitle,
      status: _statusLabel(jamaah['status']),
      onTap: packages.isEmpty
          ? () => _showMessage(
              'Belum ada paket Travel yang dapat dipilih untuk jamaah.',
            )
          : () => _openJamaahEditor(jamaah, packages),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            key: Key('jamaah-terms-${jamaah['id']}'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 36),
            ),
            onPressed: () => _openInstallmentTerms(jamaah),
            child: const Text('Termin'),
          ),
          IconButton(
            tooltip: 'Hapus jamaah',
            onPressed: () => _deleteJamaah(jamaah),
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  Future<void> _openInstallmentTerms(Map<String, dynamic> jamaah) async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => InstallmentTermsSheet(
        repository: widget.repository,
        profileId: widget.profile['id'] as String,
        jamaah: jamaah,
      ),
    );
    if (message == null || !mounted) return;
    _showMessage(message);
    _reload();
  }

  Future<void> _openPackageEditor([Map<String, dynamic>? package]) async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => PackageEditorSheet(
        repository: widget.repository,
        profileId: widget.profile['id'] as String,
        packageData: package,
      ),
    );
    if (message == null || !mounted) return;
    _showMessage(message);
    _reload();
  }

  Future<void> _deletePackage(Map<String, dynamic> package) async {
    final name = package['name'] ?? 'Paket';
    final confirmed = await _confirm(
      'Apakah Anda yakin ingin menghapus paket "$name"? Pastikan tidak ada '
      'jamaah atau jadwal yang terikat.',
    );
    if (!confirmed || !mounted) return;
    await _runAction(
      () => widget.repository.deletePackage(
        profileId: widget.profile['id'] as String,
        packageId: package['id'] as String,
      ),
      'Paket berhasil dihapus.',
    );
  }

  Future<void> _togglePackagePublication(Map<String, dynamic> package) async {
    final nextPublished = package['is_published'] != true;
    final verb = nextPublished ? 'mempublikasikan' : 'menyembunyikan';
    final confirmed = await _confirm(
      'Apakah Anda yakin ingin $verb paket "${package['name'] ?? ''}"?',
    );
    if (!confirmed || !mounted) return;
    await _runAction(
      () => widget.repository.updatePackagePublication(
        packageId: package['id'] as String,
        isPublished: nextPublished,
      ),
      nextPublished
          ? 'Paket berhasil dipublikasikan.'
          : 'Paket berhasil disembunyikan.',
    );
  }

  Future<void> _openScheduleEditor(
    List<Map<String, dynamic>> packages, {
    Map<String, dynamic>? schedule,
  }) async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ScheduleEditorSheet(
        repository: widget.repository,
        profileId: widget.profile['id'] as String,
        packages: packages,
        scheduleData: schedule,
      ),
    );
    if (message == null || !mounted) return;
    _showMessage(message);
    _reload();
  }

  Future<void> _deleteSchedule(Map<String, dynamic> schedule) async {
    final confirmed = await _confirm(
      'Hapus jadwal "${schedule['activity'] ?? 'kegiatan'}"?',
    );
    if (!confirmed || !mounted) return;
    await _runAction(
      () => widget.repository.deleteSchedule(
        profileId: widget.profile['id'] as String,
        scheduleId: schedule['id'] as String,
      ),
      'Jadwal berhasil dihapus.',
    );
  }

  Future<void> _openJamaahEditor(
    Map<String, dynamic> jamaah,
    List<Map<String, dynamic>> packages,
  ) async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => JamaahManagementSheet(
        repository: widget.repository,
        profileId: widget.profile['id'] as String,
        jamaah: jamaah,
        packages: packages,
      ),
    );
    if (message == null || !mounted) return;
    _showMessage(message);
    _reload();
  }

  Future<void> _deleteJamaah(Map<String, dynamic> jamaah) async {
    final profiles = _asMap(jamaah['profiles']);
    final name = profiles['full_name'] ?? 'Jamaah';
    final confirmed = await _confirm(
      'Apakah Anda yakin ingin menghapus data jamaah "$name"? Tindakan ini '
      'tidak dapat dibatalkan.',
    );
    if (!confirmed || !mounted) return;
    await _runAction(
      () => widget.repository.deleteJamaahByTravel(
        profileId: widget.profile['id'] as String,
        jamaahId: jamaah['id'] as String,
      ),
      'Data jamaah berhasil dihapus.',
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
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item['file_path'] != null &&
                        '${item['file_path']}'.trim().isNotEmpty)
                      IconButton(
                        key: Key('document-open-$type'),
                        tooltip: 'Buka dokumen',
                        icon: const Icon(Icons.open_in_new),
                        onPressed: () => _openPrivateFile(
                          'documents',
                          item['file_path'] as String,
                        ),
                      ),
                    IconButton(
                      key: Key('document-upload-$type'),
                      tooltip: status == 'Belum Ada'
                          ? 'Unggah dokumen'
                          : 'Ganti berkas',
                      icon: const Icon(Icons.upload_file_outlined),
                      onPressed: () => _uploadDocument(item),
                    ),
                  ],
                )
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
    List<Map<String, dynamic>> billing,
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
              key: const Key('open-transfer-payment-dialog'),
              onPressed: () => _showTransferDialog(remaining, terms),
              icon: const Icon(Icons.upload_file),
              label: const Text('Ajukan Pembayaran Transfer'),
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
            style: TextStyle(color: AppTheme.muted, fontSize: 12, height: 1.4),
          ),
        ],
      );
    }
    return _buildTravelPayments(items, terms, billing);
  }

  String _paymentJamaahName(Map<String, dynamic> payment) {
    final direct = payment['jamaah_name']?.toString().trim() ?? '';
    if (direct.isNotEmpty) return direct;
    final jamaah = _asMap(payment['jamaah']);
    final profiles = _asMap(jamaah['profiles']);
    final name = profiles['full_name']?.toString().trim() ?? '';
    return name.isEmpty ? 'Jamaah' : name;
  }

  String _paymentTypeLabel(dynamic type) {
    final value = type?.toString().trim().toLowerCase() ?? '';
    return switch (value) {
      'full' => 'Bayar Penuh',
      'installment' => 'Cicilan',
      '' => '-',
      _ => value,
    };
  }

  String _paymentMethodLabel(Map<String, dynamic> payment) {
    final method = payment['payment_method']?.toString().trim().toLowerCase() ?? '';
    final bank = payment['bank_name']?.toString().trim() ?? '';
    return switch (method) {
      'transfer' => bank.isEmpty ? 'Transfer Bank' : 'Transfer Bank ($bank)',
      'cash' => 'Tunai (Cash)',
      '' => '-',
      _ => method,
    };
  }

  Widget _buildTravelPayments(
    List<Map<String, dynamic>> items,
    List<Map<String, dynamic>> terms,
    List<Map<String, dynamic>> billing,
  ) {
    final pendingCount = items
        .where((item) => _textOf(item['status']) == 'pending')
        .length;
    final verifiedCount = items
        .where((item) => _textOf(item['status']) == 'verified')
        .length;
    final query = _paymentSearch.trim().toLowerCase();
    final filtered = items.where((payment) {
      final status = _textOf(payment['status']);
      if (_paymentFilterStatus != 'all' && status != _paymentFilterStatus) {
        return false;
      }
      if (query.isEmpty) return true;
      return [
        _paymentJamaahName(payment),
        payment['reference_number'],
        payment['bank_name'],
      ].any((value) => _textOf(value).contains(query));
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('payment-summary'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.border),
          ),
          child: Text(
            '$pendingCount menunggu verifikasi · $verifiedCount '
            'terverifikasi/lunas',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.ink,
              height: 1.35,
            ),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          key: const Key('open-cash-payment-sheet'),
          onPressed: () => _openCashSheet(billing, terms),
          icon: const Icon(Icons.payments_outlined, size: 18),
          label: const Text('Catat Pembayaran Cash'),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('payment-search-field'),
          onChanged: (value) => setState(() => _paymentSearch = value),
          decoration: const InputDecoration(
            hintText: 'Cari nama jamaah, referensi, atau bank...',
            prefixIcon: Icon(Icons.search_rounded, size: 20),
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const Key('payment-status-filter'),
          initialValue: _paymentFilterStatus,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Filter Status'),
          items: const [
            DropdownMenuItem(value: 'all', child: Text('Semua Status')),
            DropdownMenuItem(
              value: 'pending',
              child: Text('Menunggu Verifikasi'),
            ),
            DropdownMenuItem(
              value: 'verified',
              child: Text('Terverifikasi'),
            ),
            DropdownMenuItem(value: 'rejected', child: Text('Ditolak')),
          ],
          onChanged: (value) =>
              setState(() => _paymentFilterStatus = value ?? 'all'),
        ),
        const SizedBox(height: 8),
        Text(
          'Menampilkan ${filtered.length} dari ${items.length} transaksi. '
          'Pembayaran berstatus menunggu belum dihitung sebagai pembayaran '
          'terverifikasi.',
          style: const TextStyle(
            color: AppTheme.muted,
            fontSize: 11.5,
            height: 1.4,
          ),
        ),
        if (terms.isNotEmpty) ...[
          const SizedBox(height: 16),
          const _SectionTitle('Cicilan dan jatuh tempo'),
          ...terms.map(
            (term) => _DataCard(
              icon: Icons.event_available_outlined,
              title: term['title'] as String? ?? 'Termin',
              subtitle:
                  'Jatuh tempo ${_date(term['due_date'])} · Target '
                  '${_rupiah(term['amount'])}\n'
                  'Terverifikasi ${_rupiah(term['verified_amount'])} · Sisa '
                  '${_rupiah(term['remaining_amount'])}',
              status: _statusLabel(term['status']),
            ),
          ),
        ],
        const SizedBox(height: 14),
        const _SectionTitle('Verifikasi Pembayaran Transfer Bank'),
        if (items.isEmpty)
          const _EmptyCard(message: 'Belum ada transaksi pembayaran.')
        else if (filtered.isEmpty)
          const _EmptyCard(
            message:
                'Tidak ada transaksi yang cocok dengan pencarian atau filter.',
          )
        else
          ...filtered.map(_travelPaymentCard),
        const SizedBox(height: 6),
        const Text(
          'Pembayaran tunai (cash) yang dicatat langsung berstatus '
          'terverifikasi. Tagihan hanya berkurang berdasarkan pembayaran '
          'berstatus verified.',
          style: TextStyle(color: AppTheme.muted, fontSize: 11.5, height: 1.45),
        ),
      ],
    );
  }

  Widget _travelPaymentCard(Map<String, dynamic> payment) {
    final status = _textOf(payment['status']);
    final method = _textOf(payment['payment_method']);
    final isPendingTransfer = status == 'pending' && method == 'transfer';
    final notes = payment['admin_notes']?.toString().trim() ?? '';
    final noteLabel = notes.isNotEmpty
        ? notes
        : status == 'pending'
        ? '-'
        : 'Sistem/Admin';
    final rejection = payment['rejection_reason']?.toString().trim() ?? '';
    final subtitle = [
      '${_date(payment['payment_date'])} · '
          '${_paymentTypeLabel(payment['payment_type'])} · '
          '${_paymentMethodLabel(payment)}',
      'Catatan: $noteLabel',
      if (rejection.isNotEmpty) 'Alasan: $rejection',
    ].join('\n');
    return _DataCard(
      icon: Icons.payments_outlined,
      title: _rupiah(payment['amount']),
      meta: _paymentJamaahName(payment),
      subtitle: subtitle,
      status: _paymentStatus(payment['status']),
      trailing: isPendingTransfer
          ? Row(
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
            )
          : null,
    );
  }

  Future<void> _openCashSheet(
    List<Map<String, dynamic>> billing,
    List<Map<String, dynamic>> terms,
  ) async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CashPaymentSheet(
        repository: widget.repository,
        profileId: widget.profile['id'] as String,
        billing: billing,
        terms: terms,
      ),
    );
    if (message == null || !mounted) return;
    _showMessage(message);
    _reload();
  }

  Widget _buildTravelAccounts(List<Map<String, dynamic>> items) {
    final query = _accountSearch.trim().toLowerCase();
    final filtered = items.where((travel) {
      final status = _textOf(travel['verification_status']);
      if (_accountStatus != 'all' && status != _accountStatus) return false;
      if (query.isEmpty) return true;
      final owner = _asMap(travel['owner']);
      return [
        travel['name'],
        owner['full_name'],
        travel['email'],
        travel['phone'],
        travel['slug'],
      ].any((value) => _textOf(value).contains(query));
    }).toList();
    final filters = const <(String, String)>[
      ('all', 'Semua Status'),
      ('draft', 'Draft'),
      ('pending', 'Menunggu Verifikasi'),
      ('verified', 'Terverifikasi'),
      ('rejected', 'Ditolak'),
      ('suspended', 'Ditangguhkan'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Notice(
          message:
              'Platform Admin hanya melihat jumlah jamaah pada direktori ini. '
              'Buka aksi Jamaah untuk daftar hanya-baca tanpa NIK, paspor, '
              'kontak, atau dokumen.',
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('account-search-field'),
          onChanged: (value) => setState(() => _accountSearch = value),
          decoration: const InputDecoration(
            hintText: 'Cari nama, pemilik, email, telepon, atau slug...',
            prefixIcon: Icon(Icons.search_rounded, size: 20),
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          key: const Key('account-status-filter'),
          initialValue: _accountStatus,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Filter Status'),
          items: [
            for (final (value, label) in filters)
              DropdownMenuItem(value: value, child: Text(label)),
          ],
          onChanged: (value) => setState(() => _accountStatus = value ?? 'all'),
        ),
        const SizedBox(height: 8),
        Text(
          'Menampilkan ${filtered.length} dari ${items.length} akun Travel',
          key: const Key('account-count-label'),
          style: const TextStyle(
            color: AppTheme.muted,
            fontSize: 11.5,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const _EmptyCard(
            title: 'Belum ada akun Travel',
            message:
                'Travel yang mendaftar ke SAFAR akan muncul di direktori ini.',
          )
        else if (filtered.isEmpty)
          const _EmptyCard(
            title: 'Tidak ada Travel yang cocok',
            message: 'Ubah kata kunci pencarian atau filter status.',
          )
        else
          ...filtered.map(_travelAccountCard),
      ],
    );
  }

  Widget _travelAccountCard(Map<String, dynamic> travel) {
    final owner = _asMap(travel['owner']);
    final email = travel['email']?.toString().trim() ?? '';
    final phone = travel['phone']?.toString().trim() ?? '';
    final ownerName = owner['full_name']?.toString().trim() ?? '';
    final jamaahCount = _number(travel['jamaah_count']).round();
    final packageCount = _number(travel['package_count']).round();
    final contact = [
      if (email.isNotEmpty) email,
      if (phone.isNotEmpty) phone,
    ].join(' · ');
    final subtitle = [
      if (contact.isNotEmpty) contact else 'Kontak belum tersedia',
      'Pemilik: ${ownerName.isEmpty ? 'Belum tersedia' : ownerName}',
      '$jamaahCount jamaah · $packageCount paket',
      'Terdaftar ${_date(travel['created_at'])}',
    ].join('\n');
    return _DataCard(
      icon: Icons.apartment_outlined,
      title: travel['name']?.toString() ?? 'Travel',
      meta: travel['slug']?.toString(),
      subtitle: subtitle,
      status: _statusLabel(travel['verification_status']),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 36),
            ),
            onPressed: () => _showTravelJamaah(travel),
            child: const Text('Jamaah'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 36),
            ),
            onPressed: () => _showTravelDetail(travel),
            child: const Text('Detail'),
          ),
        ],
      ),
    );
  }

  void _showTravelJamaah(Map<String, dynamic> travel) {
    final future = widget.repository.getPlatformTravelJamaah(
      travel['id'] as String,
    );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.72,
        ),
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: future,
          builder: (context, snapshot) {
            final Widget content;
            if (snapshot.connectionState == ConnectionState.waiting) {
              content = const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            } else if (snapshot.hasError) {
              content = _Notice(
                message:
                    'Daftar jamaah gagal dimuat: ${friendlyError(snapshot.error!)}',
              );
            } else {
              final rows = snapshot.data ?? const <Map<String, dynamic>>[];
              content = rows.isEmpty
                  ? const _EmptyCard(
                      message: 'Belum ada jamaah terdaftar pada Travel ini.',
                    )
                  : Column(
                      children: rows
                          .map(
                            (row) => _DataCard(
                              icon: Icons.person_outline,
                              title:
                                  row['full_name']?.toString() ?? 'Jamaah',
                              subtitle:
                                  '${row['package_name'] ?? 'Paket belum dipilih'}\n'
                                  'Terdaftar ${_date(row['registered_at'])}',
                              status: _statusLabel(row['jamaah_status']),
                            ),
                          )
                          .toList(),
                    );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Jamaah ${travel['name'] ?? 'Travel'}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Mode hanya baca — tanpa NIK, paspor, kontak, atau dokumen.',
                    style: TextStyle(
                      color: AppTheme.muted,
                      fontSize: 11.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Flexible(child: SingleChildScrollView(child: content)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildNotifications(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return const _EmptyCard(
        icon: Icons.notifications_none_rounded,
        title: 'Belum ada notifikasi',
        message:
            'Pemberitahuan pembayaran, dokumen, dan jadwal akan muncul di sini.',
      );
    }
    final unread = items.where((item) => item['is_read'] != true).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (unread > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.statusRejectedSurface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppTheme.statusRejectedBorder),
              ),
              child: Text(
                '$unread baru',
                style: const TextStyle(
                  color: AppTheme.statusRejectedText,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ...items.map((item) {
          final isRead = item['is_read'] == true;
          return _DataCard(
            icon: isRead
                ? Icons.notifications_none_rounded
                : Icons.notifications_active_outlined,
            title: item['title'] as String? ?? 'Pemberitahuan',
            meta: _relativeTime(item['created_at']),
            subtitle: item['message'] as String? ?? '',
            status: isRead ? 'Dibaca' : 'Baru',
            highlighted: !isRead,
            onTap: isRead
                ? null
                : () => _runAction(
                    () => widget.repository.markNotificationRead(
                      item['id'] as String,
                    ),
                    'Notifikasi ditandai dibaca.',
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
        if (widget.section == 'Travel') {
          final reason = item['rejection_reason']?.toString().trim();
          final status = item['verification_status'] as String?;
          return _DataCard(
            icon: Icons.apartment_outlined,
            title: item['name'] as String? ?? 'Travel',
            subtitle:
                '${item['address'] ?? 'Alamat belum tersedia'}\n${item['phone'] ?? ''}'
                '${reason == null || reason.isEmpty ? '' : '\nCatatan: $reason'}',
            status: _statusLabel(status),
            onTap: () => _showTravelDetail(item),
            trailing:
                widget.role == 'platform_admin' && status == 'verified'
                ? TextButton(
                    onPressed: () => _suspendTravel(item),
                    child: const Text('Tangguhkan'),
                  )
                : null,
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

  Future<void> _openBookingSheet(Map<String, dynamic> package) async {
    final packageId = package['id']?.toString();
    if (packageId == null || packageId.isEmpty) {
      _showMessage('Paket tidak valid.');
      return;
    }
    Map<String, dynamic>? jamaah;
    try {
      jamaah = await widget.repository.jamaahForProfile(
        widget.profile['id'] as String,
      );
    } catch (_) {
      jamaah = null;
    }
    if (!mounted) return;
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BookingSheet(
        packageData: package,
        profile: widget.profile,
        jamaah: jamaah,
        repository: widget.repository,
      ),
    );
    if (result == null || !mounted) return;
    final orderNumber = result['order_number'];
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          orderNumber == null
              ? 'Booking request terkirim. Menunggu respons Travel.'
              : 'Booking request terkirim ($orderNumber). Menunggu respons Travel.',
        ),
      ),
    );
    _reload();
  }

  Future<void> _openProfileEditor(
    Map<String, dynamic> summary,
    Map<String, dynamic> jamaah,
  ) async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ProfileEditorSheet(
        role: widget.role,
        profile: summary,
        jamaah: jamaah.isEmpty ? null : jamaah,
        repository: widget.repository,
      ),
    );
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    await widget.onProfileUpdated?.call();
    if (!mounted) return;
    _reload();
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
      final extension = file.name.contains('.')
          ? file.name.split('.').last.toLowerCase()
          : '';
      if (!const ['jpg', 'jpeg', 'png', 'pdf'].contains(extension)) {
        _showMessage(
          'Format file tidak didukung. Harap unggah berkas PDF, JPG, atau PNG.',
        );
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        _showMessage(
          'Ukuran berkas melebihi batas 5MB. Silakan kompres atau pilih '
          'berkas lain.',
        );
        return;
      }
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

  Future<void> _openPrivateFile(
    String bucket,
    String path, {
    String? travelId,
  }) async {
    try {
      final url = await widget.repository.createPrivateFileUrl(
        bucket,
        path,
        travelId: travelId,
      );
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

  Future<void> _showTransferDialog(
    num remaining,
    List<Map<String, dynamic>> terms,
  ) async {
    final message = await showDialog<String>(
      context: context,
      builder: (_) => TransferPaymentDialog(
        repository: widget.repository,
        profileId: widget.profile['id'] as String,
        remaining: remaining,
        terms: terms,
      ),
    );
    if (message == null || !mounted) return;
    _showMessage(message);
    _reload();
  }

  Future<String?> _askReason(
    String title, {
    String label = 'Catatan wajib diisi',
    String confirmLabel = 'Lanjutkan',
    String emptyError = 'Alasan penolakan wajib diisi.',
  }) => showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(
      title: title,
      label: label,
      confirmLabel: confirmLabel,
      emptyError: emptyError,
    ),
  );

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

  Future<void> _suspendTravel(Map<String, dynamic> travel) async {
    final status = travel['verification_status'] as String?;
    if (status != 'verified') {
      _showMessage(
        'Penangguhan hanya diizinkan untuk Travel berstatus verified.',
      );
      return;
    }
    final reason = await _askReason(
      'Tangguhkan Travel',
      label: 'Alasan penangguhan wajib diisi',
      confirmLabel: 'Tangguhkan',
      emptyError: 'Alasan penangguhan wajib diisi.',
    );
    if (reason == null || !mounted) return;
    final validation = validateSuspendTravel(status, reason);
    if (validation != null) {
      _showMessage(validation);
      return;
    }
    await _runAction(
      () => widget.repository.suspendTravel(
        travelId: travel['id'] as String,
        reason: reason,
      ),
      'Travel berhasil ditangguhkan.',
    );
  }

  Future<void> _openLegalDocument(Map<String, dynamic> travel) async {
    final path = travel['legal_doc_path']?.toString().trim() ?? '';
    await _openPrivateFile(
      'travel-assets',
      path,
      travelId: travel['id']?.toString(),
    );
  }

  void _showTravelDetail(Map<String, dynamic> travel) {
    final summaryFuture = widget.repository.loadTravelOperationalSummary(
      travel['id'] as String,
    );
    final rawLogoUrl = travel['logo_url']?.toString().trim() ?? '';
    final logoPath = travel['logo_path']?.toString().trim() ?? '';
    final logoUrl = rawLogoUrl.isNotEmpty
        ? rawLogoUrl
        : widget.repository.travelLogoUrl(logoPath);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.86,
        ),
        child: FutureBuilder<Map<String, dynamic>>(
          future: summaryFuture,
          builder: (context, snapshot) {
            final summary = snapshot.data ?? const <String, dynamic>{};
            final owner = _asMap(travel['owner']);
            final reason = travel['rejection_reason']?.toString().trim();
            final status = travel['verification_status'] as String?;
            final description = travel['description']?.toString().trim() ?? '';
            final legalDocPath = travel['legal_doc_path']?.toString().trim() ?? '';
            final content = snapshot.hasError
                ? Text('Ringkasan operasional gagal dimuat: ${snapshot.error}')
                : snapshot.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 54,
                              height: 54,
                              child: logoUrl == null
                                  ? Container(
                                      color: AppTheme.green.withValues(
                                        alpha: 0.08,
                                      ),
                                      child: const Icon(
                                        Icons.apartment_rounded,
                                        color: AppTheme.green,
                                        size: 28,
                                      ),
                                    )
                                  : Image.network(
                                      logoUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(
                                        color: AppTheme.green.withValues(
                                          alpha: 0.08,
                                        ),
                                        child: const Icon(
                                          Icons.apartment_rounded,
                                          color: AppTheme.green,
                                          size: 28,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  travel['name'] as String? ?? 'Detail Travel',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 19,
                                    color: AppTheme.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Slug: ${travel['slug'] ?? '-'}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text('Status: ${_statusLabel(status)}'),
                      Text(
                        'Nomor PPIU: ${travel['ppiu_number'] ?? '-'}',
                      ),
                      Text(
                        'Nomor PIHK: ${travel['pihk_number'] ?? '-'}',
                      ),
                      Text('Alamat: ${travel['address'] ?? '-'}'),
                      Text('Telepon: ${travel['phone'] ?? '-'}'),
                      Text('Email: ${travel['email'] ?? '-'}'),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          description,
                          style: const TextStyle(
                            color: AppTheme.muted,
                            height: 1.45,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      const Text(
                        'Informasi Pemilik Travel',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (owner['full_name'] != null)
                        Text('Pemilik: ${owner['full_name']}'),
                      Text(
                        'Telepon Pemilik: ${owner['phone'] ?? '-'}',
                      ),
                      Text('Role Akun: ${owner['role'] ?? '-'}'),
                      Text(
                        'Terverifikasi Pada: ${_date(travel['verified_at'])}',
                      ),
                      if (reason != null && reason.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Catatan verifikasi terakhir: $reason',
                          style: const TextStyle(color: AppTheme.danger),
                        ),
                      ],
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
                        'Dokumen Legalitas (Privat)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (legalDocPath.isEmpty)
                        const Text(
                          'Travel belum mengunggah dokumen legalitas.',
                          style: TextStyle(
                            color: AppTheme.muted,
                            fontSize: 12,
                          ),
                        )
                      else
                        OutlinedButton.icon(
                          key: const Key('open-legal-document'),
                          onPressed: () => _openLegalDocument(travel),
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: const Text(
                            'Buka Dokumen Legalitas (Signed URL)',
                          ),
                        ),
                      const SizedBox(height: 12),
                      if (widget.role == 'platform_admin' &&
                          status == 'verified') ...[
                        const Text(
                          'Platform Admin dapat menangguhkan Travel terverifikasi '
                          'dengan alasan wajib.',
                          style: TextStyle(color: AppTheme.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(sheetContext).pop();
                              _suspendTravel(travel);
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.danger,
                            ),
                            icon: const Icon(
                              Icons.gpp_maybe_outlined,
                              size: 18,
                            ),
                            label: const Text('Tangguhkan Travel'),
                          ),
                        ),
                      ] else
                        const Text(
                          'Verifikasi dan penolakan izin dilakukan akun '
                          'Kemenhaj/Kemenag. Penangguhan hanya tersedia untuk '
                          'Travel berstatus verified.',
                          style: TextStyle(color: AppTheme.muted, fontSize: 12),
                        ),
                    ],
                  );
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 30),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Detail Profil & Verifikasi Legalitas Travel',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: AppTheme.muted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  content,
                ],
              ),
            );
          },
        ),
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
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
          ),
        ],
      ),
    );
  }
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
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  height: 1.2,
                  color: AppTheme.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.muted,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        if (trailing case final trailingWidget?)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 2),
            child: trailingWidget,
          ),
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 620 ? 3 : 2;
        const spacing = 10.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final metric in values)
              SizedBox(
                width: width,
                child: _MetricCard(metric: metric),
              ),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});

  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      constraints: const BoxConstraints(minHeight: 108),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(metric.icon, color: accent, size: 18),
          ),
          const SizedBox(height: 12),
          Text(
            metric.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            metric.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppTheme.muted,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _DataCard extends StatelessWidget {
  const _DataCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.meta,
    this.status,
    this.trailing,
    this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? meta;
  final String? status;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: highlighted
            ? Color.alphaBlend(
                AppTheme.green.withValues(alpha: 0.05),
                Colors.white,
              )
            : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlighted
              ? AppTheme.green.withValues(alpha: 0.25)
              : AppTheme.border,
        ),
        boxShadow: AppTheme.softShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: accent, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (highlighted) ...[
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(
                                    color: AppTheme.green,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: highlighted
                                      ? FontWeight.w800
                                      : FontWeight.w700,
                                  fontSize: 14,
                                  color: AppTheme.ink,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (meta != null && meta!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            meta!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.muted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.muted,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (status case final statusLabel?)
                    if (trailing == null) ...[
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: _StatusPill(status: statusLabel),
                      ),
                    ],
                ],
              ),
              if (trailing case final trailingWidget?) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (status case final statusLabel?)
                      Flexible(child: _StatusPill(status: statusLabel)),
                    const Spacer(),
                    trailingWidget,
                  ],
                ),
              ],
            ],
          ),
        ),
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
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accent.withValues(alpha: 0.09), Colors.white],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(13),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.28),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                    color: AppTheme.ink,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.secondaryInk,
                    fontSize: 12.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({
    required this.package,
    this.mine = false,
    this.onBook,
  });

  final Map<String, dynamic> package;
  final bool mine;
  final VoidCallback? onBook;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final travelName = package['travel_name'] as String?;
    final type = package['type'] as String? ?? '';
    final city = package['departure_city'] as String? ?? '';
    final duration = package['duration'];
    final seats = package['seats_left'];
    final isFull = seats is num && seats <= 0;
    final rating = package['average_rating'];
    final isPublished = package['is_published'];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.flight_takeoff_rounded,
                  color: accent,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      package['name'] as String? ?? 'Paket perjalanan',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: AppTheme.ink,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.apartment_rounded,
                          size: 13,
                          color: AppTheme.muted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            travelName ??
                                (mine ? 'Paket terdaftar' : 'Travel SAFAR'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _rupiah(package['price']),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'per jamaah',
                    style: TextStyle(fontSize: 9.5, color: AppTheme.muted),
                  ),
                ],
              ),
            ],
          ),
          if (mine || isPublished == false) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (mine) _PackageTag(label: 'Paket saya', color: accent),
                if (isPublished == false)
                  const _PackageTag(
                    label: 'Belum dipublikasikan',
                    color: AppTheme.warningText,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (type.isNotEmpty)
                _MetaChip(icon: Icons.category_outlined, label: type),
              if (duration != null)
                _MetaChip(
                  icon: Icons.schedule_rounded,
                  label: '$duration hari',
                ),
              if (city.isNotEmpty)
                _MetaChip(icon: Icons.place_outlined, label: city),
              if (seats != null)
                _MetaChip(
                  icon: Icons.event_seat_outlined,
                  label: 'Sisa $seats kursi',
                ),
              if (rating is num && rating > 0)
                _MetaChip(
                  icon: Icons.star_rounded,
                  label: rating.toStringAsFixed(1),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                size: 13,
                color: AppTheme.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  package['return_date'] == null
                      ? 'Berangkat ${_date(package['departure_date'])}'
                      : '${_date(package['departure_date'])} – ${_date(package['return_date'])}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.secondaryInk,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (onBook != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isFull ? null : onBook,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.how_to_reg_outlined, size: 17),
                label: Text(isFull ? 'Kuota penuh' : 'Ajukan pendaftaran'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PackageTag extends StatelessWidget {
  const _PackageTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: 0.2)),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700),
    ),
  );
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: AppTheme.canvas,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppTheme.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: AppTheme.muted),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            color: AppTheme.secondaryInk,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toLowerCase();
    final (surface, text, border) = switch (normalized) {
      'lengkap' ||
      'verified' ||
      'terverifikasi' ||
      'terkonfirmasi' ||
      'selesai' ||
      'lunas' ||
      'disetujui' ||
      'dipublikasikan' ||
      'siap berangkat' ||
      'dokumen terverifikasi' => (
        AppTheme.statusVerifiedSurface,
        AppTheme.statusVerifiedText,
        AppTheme.statusVerifiedBorder,
      ),
      'menunggu verifikasi' ||
      'pending' ||
      'baru' ||
      'menunggu' ||
      'cicilan' ||
      'hampir lengkap' ||
      'dokumen diproses' ||
      'belum lunas' ||
      'pendaftaran' ||
      'menunggu respons travel' ||
      'menunggu pembayaran' ||
      'bukti pembayaran ditinjau' => (
        AppTheme.statusPendingSurface,
        AppTheme.statusPendingText,
        AppTheme.statusPendingBorder,
      ),
      'ditolak' ||
      'rejected' ||
      'suspended' ||
      'ditangguhkan' ||
      'ditolak travel' ||
      'dibatalkan' ||
      'kedaluwarsa' ||
      'belum bayar' ||
      'perlu perbaikan' => (
        AppTheme.statusRejectedSurface,
        AppTheme.statusRejectedText,
        AppTheme.statusRejectedBorder,
      ),
      _ => (
        AppTheme.statusNeutralSurface,
        AppTheme.statusNeutralText,
        AppTheme.statusNeutralBorder,
      ),
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 118),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: text, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              status,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: text,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 16,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [accent, accent.withValues(alpha: 0.45)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: AppTheme.ink,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.message,
    this.title,
    this.icon = Icons.inbox_outlined,
  });

  final String message;
  final String? title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 24, color: accent),
          ),
          const SizedBox(height: 12),
          if (title case final heading?) ...[
            Text(
              heading,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.ink,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 5),
          ],
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.muted,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: AppTheme.warningSurface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppTheme.warningBorder),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.info_outline_rounded,
          size: 17,
          color: AppTheme.warningText,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: AppTheme.warningText,
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
        ),
      ],
    ),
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
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, size: 30, color: accent),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.muted,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
            if (action case final actionWidget?) ...[
              const SizedBox(height: 16),
              actionWidget,
            ],
          ],
        ),
      ),
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.label,
    required this.confirmLabel,
    required this.emptyError,
  });

  final String title;
  final String label;
  final String confirmLabel;
  final String emptyError;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final validation = _controller.text.trim().isEmpty
        ? widget.emptyError
        : InputValidation.rejectionReason(_controller.text);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _controller,
          maxLines: 3,
          decoration: InputDecoration(labelText: widget.label),
        ),
        if (_error case final errorMessage?)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                errorMessage,
                style: const TextStyle(color: AppTheme.danger),
              ),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
    ],
  );
}

List<Map<String, dynamic>> _rows(dynamic value) {
  if (value is! List) return const [];
  return value.map((row) => Map<String, dynamic>.from(row as Map)).toList();
}

Map<String, dynamic> _asMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : const <String, dynamic>{};

String _textOf(dynamic value) => (value ?? '').toString().trim().toLowerCase();

String _timeLabel(dynamic value) {
  final parsed = DateTime.tryParse('$value');
  if (parsed == null) return value?.toString() ?? '-';
  return '${parsed.hour.toString().padLeft(2, '0')}:'
      '${parsed.minute.toString().padLeft(2, '0')}';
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

String _relativeTime(dynamic value) {
  if (value == null) return '';
  final parsed = DateTime.tryParse('$value')?.toLocal();
  if (parsed == null) return '';
  final diff = DateTime.now().difference(parsed);
  if (diff.isNegative || diff.inMinutes < 2) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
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
  return '${parsed.day} ${months[parsed.month - 1]}';
}

String _orderStatusLabel(dynamic value) => _statusLabel(value);

String _paymentStatus(dynamic value) => _statusLabel(value);

String _roleName(dynamic role) => switch (role) {
  'platform_admin' => 'Admin Platform',
  'travel' => 'Travel',
  'jamaah' => 'Jamaah',
  _ => 'Role belum tersedia',
};

/// Menyelaraskan kode status teknis dari Supabase dengan label Indonesia web
/// SAFAR. Nilai yang sudah berupa label bebas (mis. "Dokumen Diproses") tetap
/// dipertahankan agar data administratif Travel tidak berubah makna.
String _statusLabel(dynamic status) {
  final value = status?.toString().trim() ?? '';
  if (value.isEmpty) return 'Belum tersedia';
  return switch (value.toLowerCase()) {
    'pending' || 'menunggu verifikasi' => 'Menunggu Verifikasi',
    'verified' || 'terverifikasi' || 'terkonfirmasi' => 'Terverifikasi',
    'rejected' || 'ditolak' => 'Ditolak',
    'suspended' || 'ditangguhkan' => 'Ditangguhkan',
    'approved' || 'disetujui' => 'Disetujui',
    'draft' => 'Draft',
    'published' || 'dipublikasikan' => 'Dipublikasikan',
    'unpublished' || 'belum dipublikasikan' => 'Belum dipublikasikan',
    'paid' => 'Lunas',
    'unpaid' => 'Belum Bayar',
    'overdue' => 'Jatuh Tempo Lewat',
    'active' => 'Aktif',
    'cancelled' || 'dibatalkan' => 'Dibatalkan',
    'expired' || 'kedaluwarsa' => 'Kedaluwarsa',
    'completed' || 'selesai' => 'Selesai',
    'requested' => 'Menunggu respons Travel',
    'awaiting_payment' => 'Menunggu pembayaran',
    'payment_submitted' => 'Bukti pembayaran ditinjau',
    'confirmed' => 'Terkonfirmasi',
    'lengkap' => 'Lengkap',
    'cicilan' => 'Cicilan',
    'hampir lengkap' => 'Hampir Lengkap',
    'belum lengkap' => 'Belum Lengkap',
    'belum lunas' => 'Belum Lunas',
    'dokumen terverifikasi' => 'Dokumen Terverifikasi',
    'siap berangkat' => 'Siap Berangkat',
    _ => value,
  };
}
