import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/validation/booking_payload.dart';
import '../../core/validation/cash_payment_payload.dart';
import '../../core/validation/input_validation.dart';
import '../../core/validation/installment_payload.dart';
import '../../core/validation/management_payload.dart';
import '../../core/validation/profile_payload.dart';
import '../../core/validation/travel_payload.dart';
import 'assistant_repository.dart';

const documentLabels = <String, String>{
  'ktp': 'KTP',
  'kk': 'Kartu Keluarga',
  'passport': 'Paspor',
  'foto': 'Pas Foto',
  'buku-nikah': 'Buku Nikah',
  'kesehatan': 'Dokumen Kesehatan',
};

/// Tipe notifikasi operasional Travel/Admin yang tidak boleh tampil di portal
/// jamaah, walaupun satu profil juga terhubung sebagai pemilik Travel.
const adminNotificationTypes = <String>{
  'admin_new_payment',
  'admin_new_document',
};

/// Menyaring notifikasi sesuai peran portal, sama seperti `filterNotificationsForRole`
/// pada web SAFAR. Tanpa penyaringan, notifikasi admin milik profil campuran
/// dapat muncul di kotak masuk jamaah.
List<Map<String, dynamic>> filterNotificationsForRole(
  String role,
  List<Map<String, dynamic>> items,
) {
  if (role != 'jamaah') return items;
  return items
      .where((item) => !adminNotificationTypes.contains(item['type']))
      .toList();
}

/// Menghitung notifikasi belum dibaca dengan penyaringan peran yang sama.
int unreadNotificationCountForRole(
  String role,
  List<Map<String, dynamic>> items,
) => filterNotificationsForRole(role, items)
    .where((item) => item['is_read'] != true)
    .length;

class SafarRepository {
  SafarRepository(this._client);

  final SupabaseClient _client;

  Future<AssistantReply> askAssistant(String message) {
    return AssistantRepository(_client).ask(message);
  }

  Future<Map<String, dynamic>?> jamaahForProfile(String profileId) async {
    final row = await _client
        .from('jamaah')
        .select(
          '*, packages:package_id(id, name, type, price, departure_date, return_date, duration)',
        )
        .eq('profile_id', profileId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<Map<String, dynamic>?> travelForOwner(String profileId) async {
    final row = await _client
        .from('travels')
        .select('id, name, verification_status, owner_profile_id')
        .eq('owner_profile_id', profileId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  /// Profil Travel lengkap milik akun yang sedang masuk (termasuk path logo,
  /// dokumen legalitas, dan alasan penolakan untuk halaman verifikasi).
  Future<Map<String, dynamic>?> getMyTravel(String profileId) async {
    final cleanId = profileId.trim();
    if (cleanId.isEmpty) return null;
    final row = await _client
        .from('travels')
        .select('*')
        .eq('owner_profile_id', cleanId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  /// Direktori Travel publik dari RPC yang sama dengan web: hanya Travel
  /// terverifikasi dengan izin valid, tanpa PII.
  Future<List<Map<String, dynamic>>> getPublicTravels() async {
    final response = await _client.rpc('get_public_travels');
    return _rows(response);
  }

  /// Daftar jamaah per Travel untuk Platform Admin (hanya-baca, tanpa PII
  /// sensitif seperti NIK, paspor, kontak, atau dokumen).
  Future<List<Map<String, dynamic>>> getPlatformTravelJamaah(
    String travelId,
  ) async {
    final cleanId = travelId.trim();
    if (cleanId.isEmpty) throw ArgumentError('ID Travel tidak valid.');
    final response = await _client.rpc(
      'get_platform_travel_jamaah',
      params: {'p_travel_id': cleanId},
    );
    return _rows(response);
  }

  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async {
    switch (section) {
      case 'Beranda':
        return _loadDashboard(role, profileId);
      case 'Profil':
        return _loadProfile(role, profileId);
      case 'Jamaah':
        return _loadJamaahList(profileId);
      case 'Paket':
        return _loadPackages(role, profileId);
      case 'Dokumen':
        return _loadDocuments(role, profileId);
      case 'Tagihan':
      case 'Pembayaran':
        return _loadPayments(role, profileId);
      case 'Jadwal':
        return _loadSchedules(role, profileId);
      case 'Notifikasi':
        return _loadNotifications(role, profileId);
      case 'Travel':
        return _loadTravels();
      case 'Pengguna':
        return _loadTravels();
      default:
        throw StateError('Halaman SAFAR tidak dikenal: $section');
    }
  }

  Future<Map<String, dynamic>> _loadDashboard(
    String role,
    String profileId,
  ) async {
    if (role == 'jamaah') {
      final jamaah = await jamaahForProfile(profileId);
      if (jamaah == null) {
        return {
          'summary': const {},
          'items': const [],
          'notice':
              'Data jamaah belum terhubung. Buka tab Paket untuk mengajukan booking atau hubungi Travel untuk bantuan.',
        };
      }
      final response = await _client
          .from('v_jamaah_billing_summary')
          .select('*')
          .eq('profile_id', profileId)
          .maybeSingle();
      final billing = response == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(response);
      final documents = await _documentsForJamaah(jamaah['id'] as String);
      final schedules = await _schedulesForPackage(
        jamaah['package_id'] as String?,
      );
      return {
        'summary': billing,
        'jamaah': jamaah,
        'documents': documents,
        'items': schedules.take(3).toList(),
      };
    }

    if (role == 'travel') {
      final travel = await travelForOwner(profileId);
      if (travel == null) {
        return {
          'summary': const {},
          'items': const [],
          'notice': 'Profil Travel belum tersedia untuk akun ini.',
        };
      }
      final travelId = travel['id'] as String;
      final tenantRows = await Future.wait([
        _client.from('jamaah').select('id').eq('travel_id', travelId),
        _client.from('packages').select('id').eq('travel_id', travelId),
      ]);
      final jamaahIds = _rows(tenantRows[0]).map((row) => row['id']).toList();
      final reviewCounts = jamaahIds.isEmpty
          ? [<Map<String, dynamic>>[], <Map<String, dynamic>>[]]
          : await Future.wait([
              _client
                  .from('documents')
                  .select('id')
                  .inFilter('jamaah_id', jamaahIds)
                  .eq('status', 'Menunggu Verifikasi'),
              _client
                  .from('payments')
                  .select('id')
                  .inFilter('jamaah_id', jamaahIds)
                  .eq('status', 'pending')
                  .eq('payment_method', 'transfer'),
            ]);
      return {
        'summary': {
          'travel': travel,
          'jamaah': jamaahIds.length,
          'packages': (tenantRows[1] as List).length,
          'documents': (reviewCounts[0] as List).length,
          'payments': (reviewCounts[1] as List).length,
        },
        'items': const [],
      };
    }

    final results = await Future.wait([
      _client.from('travels').select('id, verification_status'),
      _client.from('profiles').select('id'),
      _client.from('packages').select('id'),
    ]);
    final travels = _rows(results[0]);
    return {
      'summary': {
        'travels': travels.length,
        'pending': travels
            .where((row) => row['verification_status'] == 'pending')
            .length,
        'verified': travels
            .where((row) => row['verification_status'] == 'verified')
            .length,
        'users': (results[1] as List).length,
        'packages': (results[2] as List).length,
      },
      'items': const [],
    };
  }

  Future<Map<String, dynamic>> _loadProfile(
    String role,
    String profileId,
  ) async {
    final profile = await _client
        .from('profiles')
        .select('id, full_name, role, phone, created_at')
        .eq('id', profileId)
        .single();
    final items = <Map<String, dynamic>>[];
    if (role == 'jamaah') {
      final jamaah = await jamaahForProfile(profileId);
      if (jamaah != null) items.add(jamaah);
    }
    if (role == 'travel') {
      final travel = await getMyTravel(profileId);
      var licenses = const <Map<String, dynamic>>[];
      if (travel != null) {
        items.add(travel);
        final licenseRows = await _client
            .from('travel_licenses')
            .select('*')
            .eq('travel_id', travel['id'] as String)
            .order('submitted_at', ascending: false);
        licenses = _rows(licenseRows);
      }
      return {
        'summary': Map<String, dynamic>.from(profile),
        'items': items,
        'licenses': licenses,
      };
    }
    return {'summary': Map<String, dynamic>.from(profile), 'items': items};
  }

  Future<Map<String, dynamic>> _loadJamaahList(String profileId) async {
    final travel = await travelForOwner(profileId);
    if (travel == null) {
      return {
        'summary': const {},
        'items': const [],
        'notice': 'Profil Travel belum tersedia.',
      };
    }
    final data = await _client
        .from('jamaah')
        .select(
          'id, profile_id, travel_id, nik, passport_number, gender, phone, '
          'address, birth_date, status, package_id, '
          'profiles:profile_id(full_name), '
          'packages:package_id(name, price, departure_date, return_date)',
        )
        .eq('travel_id', travel['id'] as String)
        .order('created_at', ascending: false);
    final packages = await _client
        .from('packages')
        .select('id, name')
        .eq('travel_id', travel['id'] as String)
        .order('departure_date');
    return {
      'summary': const {},
      'items': _rows(data),
      'packages': _rows(packages),
    };
  }

  Future<Map<String, dynamic>> _loadPackages(
    String role,
    String profileId,
  ) async {
    if (_client.auth.currentUser == null) {
      throw StateError('Sesi Supabase berakhir. Silakan masuk kembali.');
    }
    if (role == 'jamaah') {
      final jamaah = await jamaahForProfile(profileId);
      final package = Map<String, dynamic>.from(
        jamaah?['packages'] as Map? ?? const {},
      );
      List<Map<String, dynamic>> catalog = const [];
      String? notice;
      try {
        // Katalog publik memakai RPC yang sama dengan web: hanya Travel
        // terverifikasi, izin valid, paket approved + published, tanpa PII.
        catalog = _rows(await _client.rpc('get_public_packages'));
      } catch (_) {
        notice = 'Katalog paket publik belum dapat dimuat. Tarik ke bawah untuk mencoba lagi.';
      }
      if (notice == null && package.isEmpty && catalog.isEmpty) {
        notice = 'Belum ada paket yang tayang saat ini.';
      }
      List<Map<String, dynamic>> orders = const [];
      String? ordersNotice;
      List<Map<String, dynamic>> travels = const [];
      try {
        travels = _rows(await _client.rpc('get_public_travels'));
      } catch (_) {
        travels = const [];
      }
      try {
        final orderRows = await _client
            .from('orders')
            .select(
              'id, order_number, package_id, travel_id, status, traveler_count, '
              'unit_price, total_amount, paid_amount, rejection_reason, '
              'created_at, packages:package_id(name, departure_date, return_date), '
              'travels:travel_id(name)',
            )
            .eq('customer_profile_id', profileId)
            .order('created_at', ascending: false);
        orders = _rows(orderRows);
      } catch (_) {
        ordersNotice = 'Riwayat pesanan belum dapat dimuat.';
      }
      return {
        'summary': const {},
        'items': catalog,
        'own_package': package,
        'orders': orders,
        'travels': travels,
        'orders_notice': ordersNotice,
        'notice': notice,
      };
    }
    if (role == 'platform_admin') {
      final data = await _client
          .from('packages')
          .select(
            'id, name, type, price, quota, departure_date, return_date, '
            'duration, description, is_published, moderation_status, '
            'travel:travel_id(id, name, slug, verification_status)',
          )
          .order('created_at', ascending: false);
      return {'summary': const {}, 'items': _rows(data)};
    }
    final travel = await travelForOwner(profileId);
    if (travel == null) {
      return {
        'summary': const {},
        'items': const [],
        'notice': 'Profil Travel belum tersedia.',
      };
    }
    final data = await _client
        .from('packages')
        .select(
          'id, name, type, price, quota, departure_date, return_date, '
          'duration, description, is_published, moderation_status, category',
        )
        .eq('travel_id', travel['id'] as String)
        .order('departure_date');
    return {'summary': const {}, 'items': _rows(data)};
  }

  Future<Map<String, dynamic>> _loadDocuments(
    String role,
    String profileId,
  ) async {
    String? jamaahId;
    if (role == 'jamaah') {
      final jamaah = await jamaahForProfile(profileId);
      jamaahId = jamaah?['id'] as String?;
    }
    if (role == 'jamaah' && jamaahId == null) {
      return {
        'summary': const {},
        'items': const [],
        'notice':
            'Data jamaah belum tersedia; dokumen belum dapat ditampilkan.',
      };
    }

    List<String>? travelJamaahIds;
    if (role == 'travel') {
      final travel = await travelForOwner(profileId);
      if (travel == null) {
        return {
          'summary': const {},
          'items': const [],
          'notice': 'Profil Travel belum tersedia.',
        };
      }
      travelJamaahIds = await _jamaahIdsForTravel(travel['id'] as String);
      if (travelJamaahIds.isEmpty) {
        return {'summary': const {}, 'items': const []};
      }
    }

    dynamic query = _client
        .from('documents')
        .select(
          role == 'travel'
              ? '*, jamaah:jamaah_id(id, profile_id, travel_id, profiles:profile_id(full_name))'
              : '*',
        );
    if (role == 'jamaah') {
      query = query.eq('jamaah_id', jamaahId!);
    } else {
      query = query
          .inFilter('jamaah_id', travelJamaahIds!)
          .eq('status', 'Menunggu Verifikasi');
    }
    final docs = _rows(await query.order('updated_at', ascending: false));
    if (role == 'jamaah') {
      final byType = {
        for (final doc in docs) doc['document_type'] as String: doc,
      };
      return {
        'summary': const {},
        'items': InputValidation.requiredDocuments.map((type) {
          return byType[type] ??
              {
                'document_type': type,
                'status': 'Belum Ada',
                'jamaah_id': jamaahId,
              };
        }).toList(),
      };
    }
    return {'summary': const {}, 'items': docs};
  }

  Future<List<Map<String, dynamic>>> _documentsForJamaah(
    String jamaahId,
  ) async {
    final data = await _client
        .from('documents')
        .select('document_type, status, notes')
        .eq('jamaah_id', jamaahId);
    return _rows(data);
  }

  Future<Map<String, dynamic>> _loadPayments(
    String role,
    String profileId,
  ) async {
    if (role == 'jamaah') {
      final jamaah = await jamaahForProfile(profileId);
      final jamaahId = jamaah?['id'] as String?;
      if (jamaahId == null) {
        return {
          'summary': const {},
          'items': const [],
          'notice': 'Data jamaah belum tersedia.',
        };
      }
      final values = await Future.wait([
        _client
            .from('v_jamaah_billing_summary')
            .select('*')
            .eq('jamaah_id', jamaahId)
            .maybeSingle(),
        _client
            .from('payments')
            .select(
              'id, amount, payment_type, payment_method, payment_date, status, rejection_reason, admin_notes',
            )
            .eq('jamaah_id', jamaahId)
            .order('payment_date', ascending: false),
        _client
            .from('v_installment_terms_summary')
            .select('*')
            .eq('jamaah_id', jamaahId)
            .order('term_number'),
      ]);
      return {
        'summary': values[0] == null
            ? <String, dynamic>{}
            : Map<String, dynamic>.from(values[0] as Map),
        'items': _rows(values[1]),
        'terms': _rows(values[2]),
      };
    }
    if (role == 'travel') {
      final travel = await travelForOwner(profileId);
      if (travel == null) {
        return {
          'summary': const {},
          'items': const [],
          'terms': const [],
          'billing': const [],
          'notice': 'Profil Travel belum tersedia.',
        };
      }
      final jamaahIds = await _jamaahIdsForTravel(travel['id'] as String);
      if (jamaahIds.isEmpty) {
        return {
          'summary': const {},
          'items': const [],
          'terms': const [],
          'billing': const [],
        };
      }
      final values = await Future.wait([
        _client
            .from('payments')
            .select(
              '*, jamaah(id, travel_id, profile_id, profiles:profile_id(full_name), packages:package_id(name))',
            )
            .inFilter('jamaah_id', jamaahIds)
            .order('payment_date', ascending: false),
        _client
            .from('v_installment_terms_summary')
            .select('*')
            .inFilter('jamaah_id', jamaahIds)
            .order('due_date'),
        _client
            .from('v_jamaah_billing_summary')
            .select(
              'jamaah_id, profile_id, full_name, package_id, package_name, sisa_tagihan',
            )
            .inFilter('jamaah_id', jamaahIds),
      ]);
      return {
        'summary': const {},
        'items': _rows(values[0]),
        'terms': _rows(values[1]),
        'billing': _rows(values[2]),
      };
    }
    return {
      'summary': const {},
      'items': const [],
      'notice': 'Ringkasan pembayaran tidak tersedia untuk role ini.',
    };
  }

  Future<Map<String, dynamic>> _loadSchedules(
    String role,
    String profileId,
  ) async {
    if (role == 'jamaah') {
      final jamaah = await jamaahForProfile(profileId);
      return {
        'summary': const {},
        'items': await _schedulesForPackage(jamaah?['package_id'] as String?),
      };
    }
    if (role != 'travel') {
      return {
        'summary': const {},
        'items': const [],
        'notice': 'Jadwal tidak tersedia untuk role ini.',
      };
    }
    final travel = await travelForOwner(profileId);
    if (travel == null) {
      return {
        'summary': const {},
        'items': const [],
        'notice': 'Profil Travel belum tersedia.',
      };
    }
    final packages = await _client
        .from('packages')
        .select('id, name')
        .eq('travel_id', travel['id'] as String);
    final packageRows = _rows(packages);
    if (packageRows.isEmpty) return {'summary': const {}, 'items': const []};
    final data = await _client
        .from('schedules')
        .select('*, packages:package_id(name, travel_id)')
        .inFilter('package_id', packageRows.map((row) => row['id']).toList())
        .order('date')
        .order('time');
    return {
      'summary': const {},
      'items': _rows(data),
      'packages': packageRows,
    };
  }

  Future<List<Map<String, dynamic>>> _schedulesForPackage(
    String? packageId,
  ) async {
    if (packageId == null) return const [];
    final data = await _client
        .from('schedules')
        .select('*, packages:package_id(name)')
        .eq('package_id', packageId)
        .order('date')
        .order('time');
    return _rows(data);
  }

  Future<Map<String, dynamic>> _loadNotifications(
    String role,
    String profileId,
  ) async {
    final data = await _client
        .from('notifications')
        .select('id, type, title, message, is_read, created_at')
        .eq('profile_id', profileId)
        .order('created_at', ascending: false);
    return {
      'summary': const {},
      'items': filterNotificationsForRole(role, _rows(data)),
    };
  }

  /// Jumlah notifikasi belum terbaca untuk badge lonceng di AppBar.
  /// Memakai `loadSection` agar mengikuti jalur data dan penyaringan peran yang
  /// sama dengan halaman Notifikasi (termasuk saat diuji dengan repository palsu).
  Future<int> unreadNotificationCount(String role, String profileId) async {
    final data = await loadSection(role, 'Notifikasi', profileId);
    return unreadNotificationCountForRole(role, _rows(data['items']));
  }

  Future<List<String>> _jamaahIdsForTravel(String travelId) async {
    final data = await _client
        .from('jamaah')
        .select('id')
        .eq('travel_id', travelId);
    return _rows(data).map((row) => row['id'] as String).toList();
  }

  Future<Map<String, dynamic>> _loadTravels() async {
    final data = await _client
        .from('travels')
        .select(
          'id, name, slug, verification_status, description, address, '
          'phone, email, owner_profile_id, rejection_reason, verified_at, '
          'ppiu_number, pihk_number, logo_path, legal_doc_path, created_at, '
          'owner:owner_profile_id(full_name, phone, role)',
        )
        .order('created_at', ascending: false);
    final rows = _rows(data);
    Map<String, Map<String, dynamic>> counts = const {};
    try {
      final countRows = _rows(
        await _client.rpc('get_travel_jamaah_counts'),
      );
      counts = {
        for (final row in countRows)
          if (row['travel_id'] != null) '${row['travel_id']}': row,
      };
    } catch (_) {
      counts = const {};
    }
    final items = rows.map((row) {
      final count = counts[row['id']] ?? const <String, dynamic>{};
      return {
        ...row,
        'jamaah_count': _countValue(count['jamaah_count']),
        'package_count': _countValue(count['package_count']),
      };
    }).toList();
    return {'summary': const {}, 'items': items};
  }

  Future<Map<String, dynamic>> loadTravelOperationalSummary(
    String travelId,
  ) async {
    final travel = await _client
        .from('travels')
        .select('id, name, verification_status')
        .eq('id', travelId)
        .single();
    final packageRows = await _client
        .from('packages')
        .select('id')
        .eq('travel_id', travelId);
    final jamaahRows = await _client
        .from('jamaah')
        .select('id')
        .eq('travel_id', travelId);
    final jamaahIds = _rows(jamaahRows).map((row) => row['id']).toList();
    var pendingDocuments = 0;
    var pendingPayments = 0;
    if (jamaahIds.isNotEmpty) {
      final pendingResults = await Future.wait([
        _client
            .from('documents')
            .select('id')
            .inFilter('jamaah_id', jamaahIds)
            .eq('status', 'Menunggu Verifikasi'),
        _client
            .from('payments')
            .select('id')
            .inFilter('jamaah_id', jamaahIds)
            .eq('status', 'pending')
            .eq('payment_method', 'transfer'),
      ]);
      pendingDocuments = (pendingResults[0] as List).length;
      pendingPayments = (pendingResults[1] as List).length;
    }
    return {
      'travel': Map<String, dynamic>.from(travel),
      'packages': (packageRows as List).length,
      'jamaah': jamaahIds.length,
      'pending_documents': pendingDocuments,
      'pending_payments': pendingPayments,
    };
  }

  Future<Map<String, dynamic>> _ownedTravel(String profileId) async {
    final travel = await travelForOwner(profileId);
    if (travel == null) {
      throw StateError('Profil Travel belum tersedia untuk akun ini.');
    }
    return travel;
  }

  Future<Map<String, dynamic>> _ownedPackage(
    String travelId,
    String packageId,
  ) async {
    final cleanId = packageId.trim();
    if (cleanId.isEmpty) throw ArgumentError('Paket tidak valid.');
    final row = await _client
        .from('packages')
        .select('id, travel_id, quota')
        .eq('id', cleanId)
        .maybeSingle();
    if (row == null || row['travel_id'] != travelId) {
      throw StateError('Paket tidak ditemukan atau bukan milik Travel Anda.');
    }
    return Map<String, dynamic>.from(row);
  }

  Future<List<String>> _ownedPackageIds(String travelId) async {
    final rows = _rows(
      await _client.from('packages').select('id').eq('travel_id', travelId),
    );
    return rows.map((row) => row['id'] as String).toList();
  }

  Future<int> _registeredCountForPackage(String packageId) async {
    final rows = _rows(
      await _client.from('jamaah').select('id').eq('package_id', packageId),
    );
    return rows.length;
  }

  /// Membuat profil Travel milik akun yang masuk. Payload dibatasi allowlist
  /// web dan status awal selalu `draft` (bukan dari input client).
  Future<String> createMyTravel({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    final clean = sanitizeTravelProfilePayload(payload);
    final nameError = validateTravelProfileName(
      isCreate: true,
      name: clean['name'] as String?,
    );
    if (nameError != null) throw ArgumentError(nameError);
    final existing = await travelForOwner(profileId);
    if (existing != null) {
      throw StateError('Akun Anda sudah memiliki profil Travel.');
    }
    final insert = <String, dynamic>{
      ...clean,
      'owner_profile_id': profileId,
      'verification_status': 'draft',
    };
    final slug = (insert['slug'] as String?)?.trim() ?? '';
    if (slug.isEmpty) {
      insert['slug'] = defaultTravelSlug(
        clean['name'] as String,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      );
    }
    try {
      final inserted = await _client
          .from('travels')
          .insert(insert)
          .select('id')
          .single();
      return inserted['id'] as String;
    } on PostgrestException catch (error) {
      throw StateError('Gagal membuat profil Travel: ${error.message}');
    }
  }

  /// Memperbarui profil Travel milik akun. Field verifikasi, kepemilikan, dan
  /// path storage tidak pernah dikirim dari client.
  Future<void> updateMyTravel({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    final clean = sanitizeTravelProfilePayload(payload);
    if (clean.containsKey('name')) {
      final nameError = validateTravelProfileName(
        isCreate: false,
        name: clean['name'] as String?,
      );
      if (nameError != null) throw ArgumentError(nameError);
    }
    final existing = await getMyTravel(profileId);
    if (existing == null) throw StateError('Profil Travel belum dibuat.');
    if (clean.isEmpty) return;
    try {
      await _client
          .from('travels')
          .update(clean)
          .eq('id', existing['id'] as String)
          .eq('owner_profile_id', profileId)
          .select('id')
          .single();
    } on PostgrestException catch (error) {
      throw StateError('Gagal memperbarui profil Travel: ${error.message}');
    }
  }

  /// Mengunggah logo Travel ke bucket publik `travel-logos` dan menyimpan
  /// path-nya. Berkas dihapus kembali bila pembaruan database gagal.
  Future<String> uploadTravelLogo({
    required String profileId,
    required String fileName,
    required Uint8List bytes,
  }) async {
    validateTravelFile(kind: 'logo', fileName: fileName, size: bytes.length);
    final extension = _extensionOf(fileName);
    final travel = await _ownedTravel(profileId);
    final travelId = travel['id'] as String;
    final path =
        '$travelId/logo_${DateTime.now().millisecondsSinceEpoch}.$extension';
    await _client.storage
        .from('travel-logos')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: _contentType(extension),
          ),
        );
    try {
      await _client
          .from('travels')
          .update({'logo_path': path})
          .eq('id', travelId)
          .eq('owner_profile_id', profileId)
          .select('id')
          .single();
    } catch (error) {
      try {
        await _client.storage.from('travel-logos').remove([path]);
      } catch (_) {
        // Abaikan kegagalan pembersihan agar error utama tetap dilaporkan.
      }
      rethrow;
    }
    return path;
  }

  /// Mengunggah dokumen legalitas ke bucket privat `travel-assets` dan
  /// menyimpan path-nya. Rollback berkas bila update database gagal.
  Future<String> uploadTravelLegalDocument({
    required String profileId,
    required String fileName,
    required Uint8List bytes,
  }) async {
    validateTravelFile(kind: 'legal', fileName: fileName, size: bytes.length);
    final extension = _extensionOf(fileName);
    final travel = await _ownedTravel(profileId);
    final travelId = travel['id'] as String;
    final path =
        '$travelId/legal_${DateTime.now().millisecondsSinceEpoch}.$extension';
    await _client.storage
        .from('travel-assets')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: _contentType(extension),
          ),
        );
    try {
      await _client
          .from('travels')
          .update({'legal_doc_path': path})
          .eq('id', travelId)
          .eq('owner_profile_id', profileId)
          .select('id')
          .single();
    } catch (error) {
      try {
        await _client.storage.from('travel-assets').remove([path]);
      } catch (_) {
        // Abaikan kegagalan pembersihan agar error utama tetap dilaporkan.
      }
      rethrow;
    }
    return path;
  }

  /// Mengajukan verifikasi profil Travel. Hanya status `draft`/`rejected` yang
  /// boleh diajukan, dengan syarat nama, telepon, alamat, dan dokumen legalitas.
  Future<void> submitTravelForVerification({required String profileId}) async {
    final travel = await getMyTravel(profileId);
    if (travel == null) {
      throw StateError(
        'Silakan simpan profil Travel terlebih dahulu sebelum mengajukan verifikasi.',
      );
    }
    final status = _textValue(travel['verification_status']);
    if (status != 'draft' && status != 'rejected') {
      throw StateError(
        'Pengajuan verifikasi tidak dapat dilakukan saat status '
        '"${status.isEmpty ? '-' : status}".',
      );
    }
    if (_textValue(travel['name']).trim().isEmpty ||
        _textValue(travel['phone']).trim().isEmpty ||
        _textValue(travel['address']).trim().isEmpty) {
      throw StateError(
        'Nama biro, nomor telepon, dan alamat wajib dilengkapi sebelum '
        'mengajukan verifikasi.',
      );
    }
    if (_textValue(travel['legal_doc_path']).trim().isEmpty) {
      throw StateError(
        'Dokumen legalitas (PPIU/PIHK) wajib diunggah sebelum mengajukan '
        'verifikasi.',
      );
    }
    await _client
        .from('travels')
        .update({'verification_status': 'pending'})
        .eq('id', travel['id'] as String)
        .eq('owner_profile_id', profileId)
        .select('id')
        .single();
  }

  /// Mengajukan izin PPIU/PIHK baru ke verifikator. Status selalu `pending`
  /// dan path dokumen selalu berada di folder Travel pemilik.
  Future<String> submitTravelLicense({
    required String profileId,
    required String licenseType,
    required String licenseNumber,
    String? issuedAt,
    required String expiresAt,
    required String fileName,
    required Uint8List bytes,
  }) async {
    final clean = sanitizeTravelLicensePayload({
      'license_type': licenseType,
      'license_number': licenseNumber,
      'issued_at': issuedAt,
      'expires_at': expiresAt,
    });
    validateTravelFile(kind: 'legal', fileName: fileName, size: bytes.length);
    final travel = await getMyTravel(profileId);
    if (travel == null) {
      throw StateError(
        'Simpan profil Travel terlebih dahulu sebelum mengajukan izin.',
      );
    }
    final travelId = travel['id'] as String;
    final type = clean['license_type'] as String;
    final extension = _extensionOf(fileName);
    final path =
        '$travelId/licenses/${type.toLowerCase()}_${DateTime.now().millisecondsSinceEpoch}.$extension';
    await _client.storage
        .from('travel-assets')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: _contentType(extension),
          ),
        );
    try {
      final inserted = await _client
          .from('travel_licenses')
          .insert({
            'travel_id': travelId,
            'license_type': type,
            'license_number': clean['license_number'],
            'issued_at': clean['issued_at'],
            'expires_at': clean['expires_at'],
            'document_path': path,
            'status': 'pending',
          })
          .select('id')
          .single();
      return inserted['id'] as String;
    } catch (error) {
      try {
        await _client.storage.from('travel-assets').remove([path]);
      } catch (_) {
        // Abaikan kegagalan pembersihan agar error utama tetap dilaporkan.
      }
      rethrow;
    }
  }

  /// Menghapus pengajuan izin milik Travel hanya saat masih pending, ditolak,
  /// atau kedaluwarsa, lalu membersihkan dokumen privatnya.
  Future<void> deleteTravelLicense({
    required String profileId,
    required String licenseId,
  }) async {
    final cleanId = licenseId.trim();
    if (cleanId.isEmpty) throw ArgumentError('ID izin tidak valid.');
    final travel = await _ownedTravel(profileId);
    final travelId = travel['id'] as String;
    final row = await _client
        .from('travel_licenses')
        .select('id, document_path, status')
        .eq('id', cleanId)
        .eq('travel_id', travelId)
        .maybeSingle();
    if (row == null) {
      throw StateError('Pengajuan izin tidak ditemukan.');
    }
    final validation = validateDeleteTravelLicense(row['status'] as String?);
    if (validation != null) throw StateError(validation);
    await _client
        .from('travel_licenses')
        .delete()
        .eq('id', cleanId)
        .eq('travel_id', travelId)
        .select('id')
        .single();
    final documentPath = _textValue(row['document_path']).trim();
    if (documentPath.isNotEmpty) {
      try {
        await _client.storage.from('travel-assets').remove([documentPath]);
      } catch (_) {
        // Baris izin sudah terhapus; kegagalan cleanup storage tidak fatal.
      }
    }
  }

  /// URL publik logo Travel dari bucket `travel-logos`.
  String? travelLogoUrl(String? path) {
    final clean = (path ?? '').trim();
    if (clean.isEmpty) return null;
    return _client.storage.from('travel-logos').getPublicUrl(clean);
  }

  /// Mencatat pembayaran tunai (cash) yang langsung berstatus `verified`.
  /// Jamaah wajib milik tenant Travel dan nominal mengikuti sisa tagihan.
  Future<void> submitCash({
    required String profileId,
    required String jamaahId,
    required String paymentType,
    required num amount,
    String? installmentTermId,
    String? paymentDate,
    String? notes,
  }) async {
    final cleanJamaahId = jamaahId.trim();
    if (cleanJamaahId.isEmpty) {
      throw ArgumentError('Pilih jamaah sebelum mencatat pembayaran.');
    }
    final cleanType = paymentType.trim();
    if (cleanType != 'installment' && cleanType != 'full') {
      throw ArgumentError('Jenis pembayaran tidak valid.');
    }
    final cleanDate = sanitizeCashPaymentDate(paymentDate);
    final cleanNotes = sanitizeCashNotes(notes);
    final travel = await _ownedTravel(profileId);
    final travelId = travel['id'] as String;
    final jamaah = await _client
        .from('jamaah')
        .select('id, travel_id')
        .eq('id', cleanJamaahId)
        .maybeSingle();
    if (jamaah == null || jamaah['travel_id'] != travelId) {
      throw StateError(
        'Data jamaah tidak ditemukan atau bukan milik Travel Anda.',
      );
    }
    final billing = await _client
        .from('v_jamaah_billing_summary')
        .select('sisa_tagihan')
        .eq('jamaah_id', cleanJamaahId)
        .maybeSingle();
    final remaining = billing == null ? 0.0 : _numValue(billing['sisa_tagihan']);
    final validation = validateCashPayment(
      paymentType: cleanType,
      amount: amount,
      remaining: remaining,
    );
    if (validation != null) throw ArgumentError(validation);

    final cleanTermId = (installmentTermId ?? '').trim();
    String? termId;
    if (cleanTermId.isNotEmpty) {
      if (cleanType != 'installment') {
        throw ArgumentError(
          'Pembayaran bayar penuh tidak dapat dialokasikan ke termin cicilan.',
        );
      }
      final term = await _client
          .from('v_installment_terms_summary')
          .select('*')
          .eq('term_id', cleanTermId)
          .maybeSingle();
      final termError = validateTermPaymentEligibility(
        term == null ? null : Map<String, dynamic>.from(term),
        jamaahId: cleanJamaahId,
        amount: amount,
      );
      if (termError != null) throw ArgumentError(termError);
      termId = cleanTermId;
    }
    final verifierId = _client.auth.currentUser?.id ?? profileId;
    await _client
        .from('payments')
        .insert({
          'jamaah_id': cleanJamaahId,
          'installment_term_id': termId,
          'amount': amount,
          'payment_type': cleanType,
          'payment_method': 'cash',
          'payment_date': cleanDate,
          'status': 'verified',
          'admin_notes': cleanNotes,
          'verified_by': verifierId,
          'verified_at': DateTime.now().toIso8601String(),
        })
        .select('id')
        .single();
  }

  /// Travel membuat paket baru. `travel_id` selalu diambil dari kepemilikan
  /// akun, `moderation_status`/`slug` tidak pernah dikirim, dan paket baru
  /// selalu belum dipublikasikan sampai dimoderasi Platform Admin.
  Future<String> createPackage({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    final clean = sanitizePackagePayload(payload, isCreate: true);
    final travel = await _ownedTravel(profileId);
    final inserted = await _client
        .from('packages')
        .insert({'travel_id': travel['id'], ...clean})
        .select('id')
        .single();
    return inserted['id'] as String;
  }

  /// Travel memperbarui paketnya memakai allowlist yang sama dengan web.
  Future<void> updatePackage({
    required String profileId,
    required String packageId,
    required Map<String, dynamic> payload,
  }) async {
    final travel = await _ownedTravel(profileId);
    final owned = await _ownedPackage(travel['id'] as String, packageId);
    final registered = await _registeredCountForPackage(
      owned['id'] as String,
    );
    final clean = sanitizePackagePayload(
      payload,
      registeredCount: registered,
    );
    await _client
        .from('packages')
        .update(clean)
        .eq('id', owned['id'] as String)
        .eq('travel_id', travel['id'] as String)
        .select('id')
        .single();
  }

  /// Menghapus paket hanya jika tidak ada jamaah atau jadwal terkait,
  /// mengikuti `packageService.delete` dan trigger `protect_package_delete`.
  Future<void> deletePackage({
    required String profileId,
    required String packageId,
  }) async {
    final travel = await _ownedTravel(profileId);
    final owned = await _ownedPackage(travel['id'] as String, packageId);
    final id = owned['id'] as String;
    final counts = await Future.wait([
      _client.from('jamaah').select('id').eq('package_id', id),
      _client.from('schedules').select('id').eq('package_id', id),
    ]);
    final jamaahCount = (counts[0] as List).length;
    if (jamaahCount > 0) {
      throw StateError(
        'Paket tidak dapat dihapus karena masih terhubung dengan $jamaahCount '
        'data jamaah terdaftar. Pindahkan jamaah ke paket lain terlebih dahulu.',
      );
    }
    final scheduleCount = (counts[1] as List).length;
    if (scheduleCount > 0) {
      throw StateError(
        'Paket tidak dapat dihapus karena masih memiliki $scheduleCount agenda '
        'kegiatan pada jadwal. Hapus jadwal terkait terlebih dahulu.',
      );
    }
    await _client
        .from('packages')
        .delete()
        .eq('id', id)
        .eq('travel_id', travel['id'] as String)
        .select('id')
        .single();
  }

  Future<void> createSchedule({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    final travel = await _ownedTravel(profileId);
    final allowedIds = await _ownedPackageIds(travel['id'] as String);
    final clean = sanitizeSchedulePayload(
      payload,
      allowedPackageIds: allowedIds,
    );
    await _client.from('schedules').insert(clean).select('id').single();
  }

  Future<void> updateSchedule({
    required String profileId,
    required String scheduleId,
    required Map<String, dynamic> payload,
  }) async {
    if (scheduleId.trim().isEmpty) throw ArgumentError('Jadwal tidak valid.');
    final travel = await _ownedTravel(profileId);
    final allowedIds = await _ownedPackageIds(travel['id'] as String);
    final clean = sanitizeSchedulePayload(
      payload,
      allowedPackageIds: allowedIds,
    );
    await _client
        .from('schedules')
        .update(clean)
        .eq('id', scheduleId.trim())
        .select('id')
        .single();
  }

  Future<void> deleteSchedule({
    required String profileId,
    required String scheduleId,
  }) async {
    if (scheduleId.trim().isEmpty) throw ArgumentError('Jadwal tidak valid.');
    await _ownedTravel(profileId);
    await _client
        .from('schedules')
        .delete()
        .eq('id', scheduleId.trim())
        .select('id')
        .single();
  }

  /// Travel memperbarui data administratif jamaah miliknya. Profil akun dan
  /// tenant tidak dapat dipindahtangankan; paket tujuan wajib milik Travel.
  Future<void> updateJamaahByTravel({
    required String profileId,
    required String jamaahId,
    required Map<String, dynamic> payload,
  }) async {
    if (jamaahId.trim().isEmpty) throw ArgumentError('Jamaah tidak valid.');
    final travel = await _ownedTravel(profileId);
    final clean = sanitizeJamaahManagementPayload(payload);
    final package = await _client
        .from('packages')
        .select('id')
        .eq('id', clean['package_id'] as String)
        .eq('travel_id', travel['id'] as String)
        .maybeSingle();
    if (package == null) {
      throw StateError(
        'Paket tujuan tidak ditemukan atau bukan milik Travel Anda.',
      );
    }
    await _client
        .from('jamaah')
        .update(clean)
        .eq('id', jamaahId.trim())
        .eq('travel_id', travel['id'] as String)
        .select('id')
        .single();
  }

  Future<void> deleteJamaahByTravel({
    required String profileId,
    required String jamaahId,
  }) async {
    if (jamaahId.trim().isEmpty) throw ArgumentError('Jamaah tidak valid.');
    final travel = await _ownedTravel(profileId);
    await _client
        .from('jamaah')
        .delete()
        .eq('id', jamaahId.trim())
        .eq('travel_id', travel['id'] as String)
        .select('id')
        .single();
  }

  /// Platform Admin hanya memoderasi publikasi paket (`is_published`).
  /// Status moderasi/kepemilikan paket tidak diubah dari mobile.
  Future<void> updatePackagePublication({
    required String packageId,
    required bool isPublished,
  }) async {
    final cleanId = packageId.trim();
    if (cleanId.isEmpty) throw ArgumentError('ID Paket tidak valid.');
    await _client
        .from('packages')
        .update({'is_published': isPublished})
        .eq('id', cleanId)
        .select('id')
        .single();
  }

  /// Platform Admin menangguhkan Travel terverifikasi dengan alasan wajib.
  /// Tidak ada jalur untuk menetapkan `verified` atau `rejected` dari mobile.
  Future<void> suspendTravel({
    required String travelId,
    required String reason,
  }) async {
    final cleanId = travelId.trim();
    if (cleanId.isEmpty) throw ArgumentError('ID Travel tidak valid.');
    final travel = await _client
        .from('travels')
        .select('id, verification_status')
        .eq('id', cleanId)
        .maybeSingle();
    if (travel == null) {
      throw StateError('Data Travel tidak ditemukan.');
    }
    final validation = validateSuspendTravel(
      travel['verification_status'] as String?,
      reason,
    );
    if (validation != null) throw StateError(validation);
    await _client
        .from('travels')
        .update({
          'verification_status': 'suspended',
          'rejection_reason': reason.trim(),
        })
        .eq('id', cleanId)
        .select('id')
        .single();
  }

  /// Membuat booking request melalui RPC yang sama dengan web.
  ///
  /// Mengembalikan JSON hasil RPC berisi `order_id`, `order_number`, `status`,
  /// `traveler_count`, `unit_price`, `total_amount`, `travel_id`, dan
  /// `package_id`.
  Future<Map<String, dynamic>> createBookingRequest({
    required String packageId,
    required List<Map<String, dynamic>> travelers,
    String? customerNotes,
  }) async {
    final cleanPackageId = packageId.trim();
    if (cleanPackageId.isEmpty) {
      throw ArgumentError('Paket wajib dipilih.');
    }
    final sanitizedTravelers = sanitizeBookingTravelers(travelers);
    final notes = customerNotes?.trim();
    final response = await _client.rpc(
      'create_booking_request',
      params: {
        'target_package_id': cleanPackageId,
        'travelers': sanitizedTravelers,
        'customer_notes': (notes == null || notes.isEmpty) ? null : notes,
      },
    );
    if (response is! Map) {
      throw StateError('Respons booking request tidak dikenali.');
    }
    return Map<String, dynamic>.from(response);
  }

  /// Memperbarui profil mandiri memakai allowlist yang sama dengan web.
  ///
  /// `profiles` hanya menerima `full_name` dan `phone`; data administratif
  /// `jamaah` hanya diperbarui bila baris jamaah sudah ada dan
  /// [includeJamaahData] bernilai true. NIK, role, status, dan package_id
  /// tidak pernah dikirim.
  Future<String> updateMyProfile({
    required String fullName,
    required String phone,
    String? address,
    String? passportNumber,
    String? gender,
    String? birthDate,
    bool includeJamaahData = false,
  }) async {
    final nameError = InputValidation.fullName(fullName);
    if (nameError != null) throw ArgumentError(nameError);
    final phoneError = InputValidation.phoneNumber(phone);
    if (phoneError != null) throw ArgumentError(phoneError);
    final birthError = InputValidation.birthDate(birthDate ?? '');
    if (birthError != null) throw ArgumentError(birthError);
    if (gender != null && gender.isNotEmpty) {
      final genderError = InputValidation.gender(gender);
      if (genderError != null) throw ArgumentError(genderError);
    }

    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError(
        'Sesi autentikasi tidak ditemukan atau telah berakhir. Silakan login kembali.',
      );
    }

    final payloadInput = <String, dynamic>{
      'nama_lengkap': fullName,
      'no_telepon': phone,
    };
    if (includeJamaahData) {
      payloadInput['alamat'] = address ?? '';
      payloadInput['nomor_paspor'] = passportNumber ?? '';
      if (gender != null) payloadInput['jenis_kelamin'] = gender;
      if (birthDate != null) payloadInput['tanggal_lahir'] = birthDate;
    }
    final payload = sanitizeProfilePayload(payloadInput);

    dynamic existingJamaah;
    if (includeJamaahData) {
      existingJamaah = await _client
          .from('jamaah')
          .select('id, profile_id')
          .eq('profile_id', userId)
          .maybeSingle();
    }

    try {
      await _client
          .from('profiles')
          .update(payload.profileData)
          .eq('id', userId);
    } on PostgrestException catch (exception) {
      throw StateError(
        'Gagal memperbarui profil pengguna: ${exception.message}',
      );
    }

    if (existingJamaah is Map &&
        existingJamaah['id'] != null &&
        payload.jamaahData.isNotEmpty) {
      try {
        await _client
            .from('jamaah')
            .update(payload.jamaahData)
            .eq('id', existingJamaah['id'] as String)
            .eq('profile_id', userId)
            .select('id')
            .single();
      } on PostgrestException catch (exception) {
        throw StateError(
          'Peringatan: Nama profil akun berhasil disimpan, namun data '
          'administratif jamaah gagal diperbarui: ${exception.message}',
        );
      }
      return 'Profil data jamaah berhasil diperbarui.';
    }

    if (includeJamaahData) {
      return 'Profil akun berhasil diperbarui. Data NIK, paspor, dan alamat '
          'akan dilengkapi saat Anda memesan paket.';
    }
    return 'Profil akun berhasil diperbarui.';
  }

  Future<void> uploadDocument({
    required String jamaahId,
    required String documentType,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (!InputValidation.requiredDocuments.contains(documentType)) {
      throw ArgumentError('Jenis dokumen tidak dikenali.');
    }
    final extension = fileName.split('.').last.toLowerCase();
    if (!{'jpg', 'jpeg', 'png', 'pdf'}.contains(extension)) {
      throw ArgumentError('Dokumen harus berformat JPG, PNG, atau PDF.');
    }
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw ArgumentError(
        'Ukuran berkas melebihi batas 5MB. Silakan kompres atau pilih '
        'berkas lain.',
      );
    }

    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Sesi Supabase berakhir. Silakan masuk kembali.');
    }
    final path =
        '$jamaahId/${userId}_${documentType}_${DateTime.now().millisecondsSinceEpoch}.$extension';
    await _client.storage
        .from('documents')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: _contentType(extension),
          ),
        );

    try {
      final existing = await _client
          .from('documents')
          .select('id')
          .eq('jamaah_id', jamaahId)
          .eq('document_type', documentType)
          .maybeSingle();

      if (existing == null) {
        await _client.from('documents').insert({
          'jamaah_id': jamaahId,
          'document_type': documentType,
          'file_path': path,
          'status': 'Menunggu Verifikasi',
        });
      } else {
        await _client
            .from('documents')
            .update({
              'file_path': path,
              'status': 'Menunggu Verifikasi',
              'notes': null,
              'verified_at': null,
            })
            .eq('id', existing['id'] as String)
            .select('id')
            .single();
      }
    } catch (error) {
      try {
        await _client.storage.from('documents').remove([path]);
      } catch (cleanupError) {
        throw StateError(
          'Penyimpanan dokumen gagal ($error) dan berkas sementara tidak dapat dibersihkan ($cleanupError).',
        );
      }
      rethrow;
    }
  }

  /// Mengajukan pembayaran transfer. Bila `installmentTermId` diisi (hanya
  /// untuk jenis `installment`), termin diverifikasi dulu lewat
  /// `v_installment_terms_summary` untuk memastikan kepemilikan jamaah dan
  /// sisa kuota efektif sebelum bukti diunggah.
  Future<void> submitTransfer({
    required String jamaahId,
    required num remaining,
    required num amount,
    required String paymentType,
    String? installmentTermId,
    required String bankName,
    required String referenceNumber,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (paymentType != 'full' && paymentType != 'installment') {
      throw ArgumentError('Jenis pembayaran tidak valid.');
    }
    final validation = InputValidation.transferAmount('$amount', remaining);
    if (validation != null) throw ArgumentError(validation);
    if (paymentType == 'full' && amount != remaining) {
      throw ArgumentError(
        'Bayar penuh harus sama persis dengan sisa tagihan (Rp '
        '${formatRupiahNumber(remaining)}).',
      );
    }
    if (bankName.trim().isEmpty || referenceNumber.trim().isEmpty) {
      throw ArgumentError('Nama bank dan nomor referensi wajib diisi.');
    }
    final extension = fileName.split('.').last.toLowerCase();
    if (!{'jpg', 'jpeg', 'png', 'pdf'}.contains(extension)) {
      throw ArgumentError('Bukti pembayaran harus JPG, PNG, atau PDF.');
    }
    if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
      throw ArgumentError('Ukuran bukti pembayaran maksimal 5 MB.');
    }

    String? cleanTermId;
    if (paymentType == 'installment') {
      final raw = (installmentTermId ?? '').trim();
      if (raw.isNotEmpty) {
        final term = await _client
            .from('v_installment_terms_summary')
            .select('*')
            .eq('term_id', raw)
            .maybeSingle();
        final termError = validateTermPaymentEligibility(
          term == null ? null : Map<String, dynamic>.from(term),
          jamaahId: jamaahId,
          amount: amount,
        );
        if (termError != null) throw ArgumentError(termError);
        cleanTermId = raw;
      }
    }

    final path =
        '$jamaahId/${DateTime.now().millisecondsSinceEpoch}.$extension';
    await _client.storage
        .from('payment-proofs')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: _contentType(extension),
          ),
        );
    try {
      await _client.from('payments').insert({
        'jamaah_id': jamaahId,
        'installment_term_id': cleanTermId,
        'amount': amount,
        'payment_type': paymentType,
        'payment_method': 'transfer',
        'payment_date': DateTime.now().toIso8601String().substring(0, 10),
        'bank_name': bankName.trim(),
        'reference_number': referenceNumber.trim(),
        'proof_file_path': path,
        'status': 'pending',
      });
    } catch (error) {
      try {
        await _client.storage.from('payment-proofs').remove([path]);
      } catch (cleanupError) {
        throw StateError(
          'Penyimpanan pembayaran gagal ($error) dan bukti sementara tidak dapat dibersihkan ($cleanupError).',
        );
      }
      rethrow;
    }
  }

  /// Ringkasan tagihan jamaah (`v_jamaah_billing_summary`) untuk perhitungan
  /// batas alokasi termin pada halaman jamaah Travel.
  Future<Map<String, dynamic>?> getJamaahBillingSummary(String jamaahId) async {
    final cleanId = jamaahId.trim();
    if (cleanId.isEmpty) throw ArgumentError('ID Jamaah tidak valid.');
    final row = await _client
        .from('v_jamaah_billing_summary')
        .select('*')
        .eq('jamaah_id', cleanId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  /// Daftar termin cicilan milik jamaah (view `v_installment_terms_summary`).
  Future<List<Map<String, dynamic>>> getInstallmentTerms(
    String jamaahId,
  ) async {
    final cleanId = jamaahId.trim();
    if (cleanId.isEmpty) throw ArgumentError('ID Jamaah tidak valid.');
    final data = await _client
        .from('v_installment_terms_summary')
        .select('*')
        .eq('jamaah_id', cleanId)
        .order('term_number');
    return _rows(data).map(mapInstallmentTerm).toList();
  }

  /// Membuat termin cicilan baru untuk jamaah tenant Travel. Kolom yang
  /// dikirim mengikuti `installmentService.createTerm` di web; kepemilikan
  /// tenant ditegakkan RLS `installment_terms`.
  Future<String> createInstallmentTerm({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    final clean = sanitizeInstallmentTermPayload(payload);
    final cleanProfile = profileId.trim();
    final insert = <String, dynamic>{
      ...clean,
      'created_by': cleanProfile.isEmpty ? null : cleanProfile,
    };
    try {
      final row = await _client
          .from('installment_terms')
          .insert(insert)
          .select('id')
          .single();
      return '${row['id']}';
    } on PostgrestException catch (exception) {
      if (exception.code == '23505') {
        throw StateError(
          'Nomor termin ${clean['term_number']} sudah ada untuk jamaah ini.',
        );
      }
      rethrow;
    }
  }

  /// Mengubah termin cicilan. `jamaah_id` tetap wajib ada di payload untuk
  /// validasi yang sama dengan `installmentService.updateTerm` di web.
  Future<void> updateInstallmentTerm({
    required String termId,
    required Map<String, dynamic> payload,
  }) async {
    final cleanId = termId.trim();
    if (cleanId.isEmpty) throw ArgumentError('ID termin tidak valid.');
    final clean = sanitizeInstallmentTermPayload(payload);
    final updateData = <String, dynamic>{
      'term_number': clean['term_number'],
      'title': clean['title'],
      'amount': clean['amount'],
      'due_date': clean['due_date'],
      'notes': clean['notes'],
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    try {
      await _client
          .from('installment_terms')
          .update(updateData)
          .eq('id', cleanId)
          .select('id')
          .single();
    } on PostgrestException catch (exception) {
      if (exception.code == '23505') {
        throw StateError(
          'Nomor termin ${clean['term_number']} sudah ada untuk jamaah ini.',
        );
      }
      rethrow;
    }
  }

  /// Menghapus termin cicilan. Termin yang memiliki pembayaran berstatus
  /// `verified` atau `pending` tidak dapat dihapus.
  Future<void> deleteInstallmentTerm({required String termId}) async {
    final cleanId = termId.trim();
    if (cleanId.isEmpty) throw ArgumentError('ID termin tidak valid.');
    final linked = _rows(
      await _client
          .from('payments')
          .select('id, status, amount')
          .eq('installment_term_id', cleanId),
    );
    final activeCount = linked
        .where((row) {
          final status = row['status']?.toString().trim();
          return status == 'verified' || status == 'pending';
        })
        .length;
    if (activeCount > 0) {
      throw StateError(
        'Termin tidak dapat dihapus karena memiliki $activeCount transaksi '
        'pembayaran terhubung.',
      );
    }
    await _client
        .from('installment_terms')
        .delete()
        .eq('id', cleanId)
        .select('id')
        .single();
  }

  Future<void> verifyDocument({
    required String documentId,
    required String status,
    String notes = '',
  }) async {
    if (!{'Lengkap', 'Ditolak'}.contains(status)) {
      throw ArgumentError('Status verifikasi dokumen tidak valid.');
    }
    if (status == 'Ditolak' && InputValidation.rejectionReason(notes) != null) {
      throw ArgumentError('Alasan penolakan wajib diisi.');
    }
    await _client
        .from('documents')
        .update({
          'status': status,
          'notes': notes.trim().isEmpty ? null : notes.trim(),
          'verified_at': status == 'Lengkap'
              ? DateTime.now().toIso8601String()
              : null,
        })
        .eq('id', documentId)
        .select('id')
        .single();
  }

  Future<void> verifyPayment({
    required String paymentId,
    required String status,
    String reason = '',
  }) async {
    if (!{'verified', 'rejected'}.contains(status)) {
      throw ArgumentError('Status pembayaran tidak valid.');
    }
    if (status == 'rejected' &&
        InputValidation.rejectionReason(reason) != null) {
      throw ArgumentError('Alasan penolakan wajib diisi.');
    }
    await _client
        .from('payments')
        .update({
          'status': status,
          'verified_by': _client.auth.currentUser!.id,
          'verified_at': DateTime.now().toIso8601String(),
          'rejection_reason': status == 'rejected' ? reason.trim() : null,
          'admin_notes': status == 'verified'
              ? 'Pembayaran diverifikasi melalui aplikasi SAFAR.'
              : null,
        })
        .eq('id', paymentId)
        .eq('payment_method', 'transfer')
        .eq('status', 'pending')
        .select('id')
        .single();
  }

  Future<String> createPrivateFileUrl(
    String bucket,
    String path, {
    String? travelId,
  }) async {
    final cleanPath = path.trim();
    final cleanTravelId = (travelId ?? '').trim();
    if (!{'documents', 'payment-proofs', 'travel-assets'}.contains(bucket) ||
        cleanPath.isEmpty ||
        cleanPath.contains('..') ||
        cleanPath.startsWith('http://') ||
        cleanPath.startsWith('https://')) {
      throw ArgumentError('Berkas privat tidak valid.');
    }
    if (cleanTravelId.isNotEmpty) {
      if (!InputValidation.isUuid(cleanTravelId)) {
        throw ArgumentError('ID Travel tidak valid.');
      }
      if (!cleanPath.startsWith('$cleanTravelId/')) {
        throw ArgumentError(
          'Path dokumen legalitas tidak sesuai dengan Travel terkait.',
        );
      }
    }
    final response = await _client.storage
        .from(bucket)
        .createSignedUrl(cleanPath, 300);
    return response;
  }

  Future<void> markNotificationRead(String notificationId) async {
    final marked = await _client.rpc(
      'mark_notification_as_read',
      params: {'target_notification_id': notificationId},
    );
    if (marked != true) {
      throw StateError('Notifikasi tidak ditemukan atau sudah dibaca.');
    }
  }

  Future<void> markAllNotificationsRead() async {
    await _client.rpc('mark_all_notifications_as_read');
  }

  static List<Map<String, dynamic>> _rows(dynamic data) => (data as List)
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList();

  static String _textValue(dynamic value) => value == null ? '' : '$value';

  static num _numValue(dynamic value) =>
      value is num ? value : num.tryParse('${value ?? ''}') ?? 0;

  static int _countValue(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  static String _extensionOf(String fileName) => fileName.contains('.')
      ? fileName.split('.').last.toLowerCase()
      : '';

  static String _contentType(String extension) => switch (extension) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    _ => 'application/octet-stream',
  };
}
