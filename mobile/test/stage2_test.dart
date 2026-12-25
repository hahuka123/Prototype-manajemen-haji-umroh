import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/validation/cash_payment_payload.dart';
import 'package:mobile/core/validation/travel_payload.dart';
import 'package:mobile/data/repositories/safar_repository.dart';
import 'package:mobile/pages/section_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Stage2Repository extends SafarRepository {
  _Stage2Repository(super.client);

  Map<String, dynamic>? profileTravel;
  List<Map<String, dynamic>> profileLicenses = [];
  List<Map<String, dynamic>> travels = [];
  List<Map<String, dynamic>> jamaahRows = [];
  List<Map<String, dynamic>> payments = [];
  List<Map<String, dynamic>> terms = [];
  List<Map<String, dynamic>> billing = [];
  List<Map<String, dynamic>> packages = [];
  List<Map<String, dynamic>> travelsMarket = [];
  List<Map<String, dynamic>> orders = [];

  Map<String, dynamic>? createdTravelPayload;
  Map<String, dynamic>? updatedTravelPayload;
  int profileLoadCount = 0;
  int submitVerificationCalls = 0;
  String? deletedLicenseId;
  Map<String, dynamic>? submittedLicense;
  Map<String, dynamic>? submittedCash;
  String? requestedJamaahTravelId;

  @override
  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async {
    switch (section) {
      case 'Profil':
        profileLoadCount++;
        return {
          'summary': {'id': profileId, 'full_name': 'Travel Uji', 'role': role},
          'items': profileTravel == null
              ? <Map<String, dynamic>>[]
              : [Map<String, dynamic>.from(profileTravel!)],
          'licenses': profileLicenses
              .map((item) => Map<String, dynamic>.from(item))
              .toList(),
        };
      case 'Pengguna':
      case 'Travel':
        return {
          'summary': const {},
          'items': travels.map((item) => Map<String, dynamic>.from(item)).toList(),
        };
      case 'Pembayaran':
        return {
          'summary': const {},
          'items': payments.map((item) => Map<String, dynamic>.from(item)).toList(),
          'terms': terms.map((item) => Map<String, dynamic>.from(item)).toList(),
          'billing': billing.map((item) => Map<String, dynamic>.from(item)).toList(),
        };
      case 'Paket':
        return {
          'summary': const {},
          'items': packages.map((item) => Map<String, dynamic>.from(item)).toList(),
          'own_package': const {},
          'orders': orders.map((item) => Map<String, dynamic>.from(item)).toList(),
          'travels': travelsMarket
              .map((item) => Map<String, dynamic>.from(item))
              .toList(),
          'notice': null,
        };
      default:
        return {'summary': const {}, 'items': const []};
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getPlatformTravelJamaah(
    String travelId,
  ) async {
    requestedJamaahTravelId = travelId;
    return jamaahRows.map((item) => Map<String, dynamic>.from(item)).toList();
  }

  @override
  Future<Map<String, dynamic>> loadTravelOperationalSummary(
    String travelId,
  ) async => {
    'jamaah': 3,
    'packages': 2,
    'pending_documents': 1,
    'pending_payments': 1,
  };

  @override
  Future<String> createMyTravel({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    final clean = sanitizeTravelProfilePayload(payload);
    final error = validateTravelProfileName(
      isCreate: true,
      name: clean['name'] as String?,
    );
    if (error != null) throw ArgumentError(error);
    createdTravelPayload = clean;
    profileTravel = {
      ...clean,
      'id': 'travel-created',
      'owner_profile_id': profileId,
      'verification_status': 'draft',
      'slug': clean['slug'] ??
          defaultTravelSlug(clean['name'] as String, timestampMs: 1),
      'logo_path': null,
      'legal_doc_path': null,
      'rejection_reason': null,
    };
    return 'travel-created';
  }

  @override
  Future<void> updateMyTravel({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    final clean = sanitizeTravelProfilePayload(payload);
    if (clean.containsKey('name')) {
      final error = validateTravelProfileName(
        isCreate: false,
        name: clean['name'] as String?,
      );
      if (error != null) throw ArgumentError(error);
    }
    updatedTravelPayload = clean;
    profileTravel = {...?profileTravel, ...clean};
  }

  @override
  Future<void> submitTravelForVerification({
    required String profileId,
  }) async {
    submitVerificationCalls++;
    final travel = profileTravel;
    if (travel == null) {
      throw StateError(
        'Silakan simpan profil Travel terlebih dahulu sebelum mengajukan verifikasi.',
      );
    }
    final status = '${travel['verification_status'] ?? ''}'.trim();
    if (status != 'draft' && status != 'rejected') {
      throw StateError(
        'Pengajuan verifikasi tidak dapat dilakukan saat status "$status".',
      );
    }
    if ('${travel['name'] ?? ''}'.trim().isEmpty ||
        '${travel['phone'] ?? ''}'.trim().isEmpty ||
        '${travel['address'] ?? ''}'.trim().isEmpty) {
      throw StateError(
        'Nama biro, nomor telepon, dan alamat wajib dilengkapi sebelum mengajukan verifikasi.',
      );
    }
    if ('${travel['legal_doc_path'] ?? ''}'.trim().isEmpty) {
      throw StateError(
        'Dokumen legalitas (PPIU/PIHK) wajib diunggah sebelum mengajukan verifikasi.',
      );
    }
    profileTravel = {
      ...travel,
      'verification_status': 'pending',
      'rejection_reason': null,
    };
  }

  @override
  Future<void> deleteTravelLicense({
    required String profileId,
    required String licenseId,
  }) async {
    deletedLicenseId = licenseId;
    profileLicenses.removeWhere((item) => item['id'] == licenseId);
  }

  @override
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
    submittedLicense = {
      ...clean,
      'file': fileName,
      'size': bytes.length,
    };
    final id = 'lic-${profileLicenses.length + 1}';
    profileLicenses.insert(0, {
      'id': id,
      'travel_id': profileTravel?['id'],
      'license_type': clean['license_type'],
      'license_number': clean['license_number'],
      'issued_at': clean['issued_at'],
      'expires_at': clean['expires_at'],
      'document_path': '${profileTravel?['id']}/licenses/x.pdf',
      'status': 'pending',
    });
    return id;
  }

  @override
  Future<void> submitCash({
    required String profileId,
    required String jamaahId,
    required String paymentType,
    required num amount,
    String? installmentTermId,
    String? paymentDate,
    String? notes,
  }) async {
    submittedCash = {
      'profileId': profileId,
      'jamaahId': jamaahId,
      'paymentType': paymentType,
      'amount': amount,
      'installmentTermId': installmentTermId,
      'paymentDate': sanitizeCashPaymentDate(paymentDate),
      'notes': sanitizeCashNotes(notes),
    };
  }
}

SupabaseClient _testClient() => SupabaseClient(
  'https://example.supabase.co',
  'test-publishable-key',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

void _useViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpSection(
  WidgetTester tester, {
  required String role,
  required String section,
  required SafarRepository repository,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SectionPage(
          key: ValueKey('$role-$section-${identityHashCode(repository)}'),
          role: role,
          profile: {
            'id': 'profile-1',
            'full_name': 'Pengguna Uji',
            'role': role,
            'phone': '081200000000',
          },
          section: section,
          repository: repository,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enterVisible(
  WidgetTester tester,
  Finder finder,
  String text,
) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.enterText(finder, text);
  await tester.pumpAndSettle();
}

String _dateOnly(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

void main() {
  group('validasi Tahap 2', () {
    test('sanitizeTravelProfilePayload memakai allowlist dan normalisasi', () {
      final clean = sanitizeTravelProfilePayload({
        'name': '  PT Safar Berkah  ',
        'slug': '  Safar_Berkah!! 2026  ',
        'email': '  INFO@SAFAR.ID ',
        'phone': '   ',
        'ppiu_number': ' U.123 ',
        'pihk_number': '',
        'address': 'Jl. Merdeka',
        'description': 'Biro resmi',
        'id': 'bukan-dari-client',
        'owner_profile_id': 'pemilik-palsu',
        'verification_status': 'verified',
        'verified_by': 'x',
        'verified_at': '2026-01-01',
        'rejection_reason': 'x',
        'logo_path': 'tr/logo.png',
        'legal_doc_path': 'tr/legal.pdf',
        'created_at': '2026-01-01',
        'updated_at': '2026-01-01',
      });
      expect(clean['name'], 'PT Safar Berkah');
      expect(clean['slug'], 'safar-berkah-2026');
      expect(clean['email'], 'info@safar.id');
      expect(clean['phone'], isNull);
      expect(clean['ppiu_number'], 'U.123');
      expect(clean['pihk_number'], isNull);
      expect(clean['address'], 'Jl. Merdeka');
      for (final blocked in travelProfileBlockedFields) {
        expect(clean.containsKey(blocked), isFalse, reason: blocked);
      }
    });

    test('slug kosong menjadi null dan default slug memakai timestamp', () {
      final clean = sanitizeTravelProfilePayload({'slug': '  !!!  '});
      expect(clean.containsKey('slug'), isTrue);
      expect(clean['slug'], isNull);
      expect(normalizeTravelSlug('--A__B  C--'), 'a-b-c');
      expect(
        defaultTravelSlug('PT Safar Berkah', timestampMs: 1766300000000),
        startsWith('pt-safar-berkah-'),
      );
    });

    test('validateTravelProfileName mengikuti create/update web', () {
      expect(validateTravelProfileName(isCreate: true, name: 'A'), isNotNull);
      expect(validateTravelProfileName(isCreate: true, name: '  '), isNotNull);
      expect(validateTravelProfileName(isCreate: true, name: 'PT'), isNull);
      expect(validateTravelProfileName(isCreate: false, name: null), isNull);
      expect(validateTravelProfileName(isCreate: false, name: ''), isNotNull);
    });

    test('validateTravelFile membatasi format dan ukuran', () {
      expect(
        () => validateTravelFile(
          kind: 'logo',
          fileName: 'logo.svg',
          size: 100,
        ),
        throwsArgumentError,
      );
      expect(
        () => validateTravelFile(
          kind: 'logo',
          fileName: 'logo.png',
          size: 2 * 1024 * 1024 + 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => validateTravelFile(
          kind: 'logo',
          fileName: 'logo.webp',
          size: 100,
        ),
        returnsNormally,
      );
      expect(
        () => validateTravelFile(
          kind: 'legal',
          fileName: 'legal.pdf',
          size: 5 * 1024 * 1024,
        ),
        returnsNormally,
      );
      expect(
        () => validateTravelFile(
          kind: 'legal',
          fileName: 'legal.pdf',
          size: 5 * 1024 * 1024 + 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => validateTravelFile(
          kind: 'legal',
          fileName: 'legal.docx',
          size: 100,
        ),
        throwsArgumentError,
      );
    });

    test('sanitizeTravelLicensePayload memvalidasi izin PPIU/PIHK', () {
      final clean = sanitizeTravelLicensePayload(
        {
          'license_type': 'ppiu',
          'license_number': ' U.777 ',
          'issued_at': '2026-01-10',
          'expires_at': '2027-01-10',
        },
        today: DateTime(2026, 12, 21),
      );
      expect(clean, {
        'license_type': 'PPIU',
        'license_number': 'U.777',
        'issued_at': '2026-01-10',
        'expires_at': '2027-01-10',
      });

      final withoutIssued = sanitizeTravelLicensePayload(
        {
          'license_type': 'PIHK',
          'license_number': 'HK.1',
          'issued_at': '',
          'expires_at': '2027-06-30',
        },
        today: DateTime(2026, 12, 21),
      );
      expect(withoutIssued['issued_at'], isNull);

      expect(
        () => sanitizeTravelLicensePayload(
          {'license_type': 'Lain', 'license_number': '1', 'expires_at': '2027-01-01'},
          today: DateTime(2026, 12, 21),
        ),
        throwsArgumentError,
      );
      expect(
        () => sanitizeTravelLicensePayload(
          {'license_type': 'PPIU', 'license_number': ' ', 'expires_at': '2027-01-01'},
          today: DateTime(2026, 12, 21),
        ),
        throwsArgumentError,
      );
      expect(
        () => sanitizeTravelLicensePayload(
          {'license_type': 'PPIU', 'license_number': '1', 'expires_at': '2027-02-30'},
          today: DateTime(2026, 12, 21),
        ),
        throwsArgumentError,
      );
      expect(
        () => sanitizeTravelLicensePayload(
          {
            'license_type': 'PPIU',
            'license_number': '1',
            'issued_at': '2027-01-10',
            'expires_at': '2027-01-10',
          },
          today: DateTime(2026, 12, 21),
        ),
        throwsArgumentError,
      );
      expect(
        () => sanitizeTravelLicensePayload(
          {'license_type': 'PPIU', 'license_number': '1', 'expires_at': '2026-12-21'},
          today: DateTime(2026, 12, 21),
        ),
        throwsArgumentError,
      );
      expect(validateDeleteTravelLicense('pending'), isNull);
      expect(validateDeleteTravelLicense('rejected'), isNull);
      expect(validateDeleteTravelLicense('expired'), isNull);
      expect(validateDeleteTravelLicense('verified'), isNotNull);
      expect(validateDeleteTravelLicense('suspended'), isNotNull);
    });

    test('filterPublicTravels dan packagesForTravel menyaring direktori', () {
      final travels = [
        {
          'id': 't1',
          'name': 'Nusantara Wisata',
          'description': 'Spesialis umroh',
          'address': 'Jakarta',
          'ppiu_number': 'U.123',
          'pihk_number': null,
        },
        {
          'id': 't2',
          'name': 'Berkah Mandiri',
          'description': null,
          'address': 'Bandung',
          'ppiu_number': null,
          'pihk_number': 'HK.456',
        },
      ];
      expect(filterPublicTravels(travels, ''), hasLength(2));
      expect(filterPublicTravels(travels, 'berkah').single['id'], 't2');
      expect(filterPublicTravels(travels, 'JAKARTA').single['id'], 't1');
      expect(filterPublicTravels(travels, 'hk.456').single['id'], 't2');
      expect(filterPublicTravels(travels, 'u.123').single['id'], 't1');
      expect(filterPublicTravels(travels, 'tidak-ada'), isEmpty);

      final packages = [
        {'id': 'p1', 'travel_id': 't1'},
        {'id': 'p2', 'travel_id': 't2'},
        {'id': 'p3', 'travel_id': 't1'},
      ];
      expect(
        packagesForTravel(packages, 't1').map((item) => item['id']),
        ['p1', 'p3'],
      );
      expect(packagesForTravel(packages, ''), isEmpty);
    });

    test('validasi pembayaran tunai dan termin mengikuti web', () {
      expect(formatRupiahNumber(4000000), '4.000.000');
      expect(formatRupiahNumber(0), '0');
      expect(
        sanitizeCashPaymentDate('', today: DateTime(2026, 12, 21)),
        '2026-12-21',
      );
      expect(sanitizeCashPaymentDate(' 2026-12-01 '), '2026-12-01');
      expect(() => sanitizeCashPaymentDate('2026-02-30'), throwsArgumentError);
      expect(() => sanitizeCashPaymentDate('21-12-2026'), throwsArgumentError);

      expect(
        validateCashPayment(paymentType: 'installment', amount: 0, remaining: 100),
        isNotNull,
      );
      expect(
        validateCashPayment(paymentType: 'cicilan', amount: 10, remaining: 100),
        isNotNull,
      );
      expect(
        validateCashPayment(paymentType: 'full', amount: 50, remaining: 0),
        'Jamaah ini sudah Lunas.',
      );
      expect(
        validateCashPayment(paymentType: 'full', amount: 90, remaining: 100),
        contains('Bayar penuh harus sama persis'),
      );
      expect(
        validateCashPayment(paymentType: 'installment', amount: 120, remaining: 100),
        contains('Sisa tagihan: Rp 100'),
      );
      expect(
        validateCashPayment(paymentType: 'full', amount: 100, remaining: 100),
        isNull,
      );
      expect(
        validateCashPayment(paymentType: 'installment', amount: 50, remaining: 100),
        isNull,
      );

      final term = {
        'jamaah_id': 'j1',
        'target_amount': 1000000,
        'amount': 1000000,
        'verified_amount': 200000,
        'pending_amount': 100000,
      };
      expect(
        validateTermPaymentEligibility(term, jamaahId: 'j1', amount: 700000),
        isNull,
      );
      expect(
        validateTermPaymentEligibility(term, jamaahId: 'j1', amount: 700001),
        contains('melebihi sisa kuota termin'),
      );
      expect(
        validateTermPaymentEligibility(term, jamaahId: 'j2', amount: 100),
        'Termin cicilan tidak sesuai dengan identitas jamaah.',
      );
      expect(
        validateTermPaymentEligibility(null, jamaahId: 'j1', amount: 100),
        'Jadwal termin cicilan tidak ditemukan.',
      );
      final legacyTerm = {
        'jamaah_id': 'j1',
        'amount': 500000,
        'verified_amount': 500000,
        'pending_amount': 100000,
      };
      expect(
        validateTermPaymentEligibility(legacyTerm, jamaahId: 'j1', amount: 1),
        contains('Sisa kuota tersedia: Rp 0'),
      );
      expect(sanitizeCashNotes('  '), 'Pembayaran tunai di kantor biro');
      expect(sanitizeCashNotes(' Diterima kasir '), 'Diterima kasir');
    });

    test('repository menolak input tidak valid sebelum memanggil jaringan', () async {
      final repository = SafarRepository(_testClient());
      await expectLater(
        repository.getPlatformTravelJamaah('   '),
        throwsArgumentError,
      );
      await expectLater(
        repository.createMyTravel(profileId: 'p', payload: {'name': 'A'}),
        throwsArgumentError,
      );
      await expectLater(
        repository.updateMyTravel(profileId: 'p', payload: {'name': ''}),
        throwsArgumentError,
      );
      await expectLater(
        repository.submitCash(
          profileId: 'p',
          jamaahId: '',
          paymentType: 'full',
          amount: 100,
        ),
        throwsArgumentError,
      );
      await expectLater(
        repository.submitCash(
          profileId: 'p',
          jamaahId: 'j',
          paymentType: 'lain',
          amount: 100,
        ),
        throwsArgumentError,
      );
      await expectLater(
        repository.submitCash(
          profileId: 'p',
          jamaahId: 'j',
          paymentType: 'full',
          amount: 100,
          paymentDate: '21/12/2026',
        ),
        throwsArgumentError,
      );
      await expectLater(
        repository.deleteTravelLicense(profileId: 'p', licenseId: '  '),
        throwsArgumentError,
      );
      await expectLater(
        repository.submitTravelLicense(
          profileId: 'p',
          licenseType: 'PPIU',
          licenseNumber: '',
          expiresAt: '2027-01-01',
          fileName: 'legal.pdf',
          bytes: Uint8List(10),
        ),
        throwsArgumentError,
      );
    });
  });

  group('UI Tahap 2', () {
    testWidgets('Akun Travel: kartu, pencarian, filter status, Jamaah, Detail', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1500));
      final repository = _Stage2Repository(_testClient())
        ..travels = [
          {
            'id': 't1',
            'name': 'Safar Travel Nusantara',
            'slug': 'safar-travel',
            'verification_status': 'verified',
            'email': 'halo@safar.id',
            'phone': '0811111111',
            'created_at': '2026-12-01T00:00:00Z',
            'jamaah_count': 12,
            'package_count': 3,
            'owner': {'full_name': 'Hasan Owner'},
          },
          {
            'id': 't2',
            'name': 'Travel Menunggu',
            'slug': 'travel-menunggu',
            'verification_status': 'pending',
            'email': 'halo@pending.id',
            'phone': '0822222222',
            'created_at': '2026-12-02T00:00:00Z',
            'jamaah_count': 2,
            'package_count': 1,
            'owner': {'full_name': 'Budi Pemilik'},
          },
          {
            'id': 't3',
            'name': 'Travel Ditolak',
            'verification_status': 'rejected',
            'jamaah_count': 0,
            'package_count': 0,
          },
          {
            'id': 't4',
            'name': 'Travel Ditangguhkan',
            'verification_status': 'suspended',
            'jamaah_count': 4,
            'package_count': 2,
          },
          {
            'id': 't5',
            'name': 'Travel Draft',
            'verification_status': 'draft',
            'jamaah_count': 0,
            'package_count': 0,
          },
        ]
        ..jamaahRows = [
          {
            'jamaah_id': 'j1',
            'full_name': 'Budi Jamaah',
            'package_name': 'Umroh 9 Hari',
            'jamaah_status': 'Dokumen Diproses',
            'registered_at': '2026-12-05T00:00:00Z',
          },
        ];

      await _pumpSection(
        tester,
        role: 'platform_admin',
        section: 'Pengguna',
        repository: repository,
      );

      expect(find.text('Akun Travel'), findsOneWidget);
      expect(find.textContaining('Direktori Akun'), findsOneWidget);
      expect(find.text('Menampilkan 5 dari 5 akun Travel'), findsOneWidget);
      expect(find.text('Terverifikasi'), findsOneWidget);
      expect(find.text('Menunggu Verifikasi'), findsOneWidget);
      expect(find.text('Ditolak'), findsOneWidget);
      expect(find.text('Ditangguhkan'), findsOneWidget);
      expect(find.text('Draft'), findsOneWidget);
      expect(find.textContaining('12 jamaah · 3 paket'), findsOneWidget);
      expect(find.textContaining('Pemilik: Hasan Owner'), findsOneWidget);
      expect(find.textContaining('Terdaftar 1 Des 2026'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('account-search-field')),
        'safar',
      );
      await tester.pumpAndSettle();
      expect(find.text('Menampilkan 1 dari 5 akun Travel'), findsOneWidget);
      expect(find.text('Safar Travel Nusantara'), findsOneWidget);
      expect(find.text('Travel Draft'), findsNothing);

      await tester.enterText(
        find.byKey(const Key('account-search-field')),
        'tidak-ada',
      );
      await tester.pumpAndSettle();
      expect(find.text('Menampilkan 0 dari 5 akun Travel'), findsOneWidget);
      expect(find.text('Tidak ada Travel yang cocok'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('account-search-field')),
        '',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('account-status-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terverifikasi').last);
      await tester.pumpAndSettle();
      expect(find.text('Menampilkan 1 dari 5 akun Travel'), findsOneWidget);
      expect(find.text('Safar Travel Nusantara'), findsOneWidget);
      expect(find.text('Travel Menunggu'), findsNothing);

      await _tapVisible(tester, find.text('Jamaah'));
      expect(repository.requestedJamaahTravelId, 't1');
      expect(find.text('Jamaah Safar Travel Nusantara'), findsOneWidget);
      expect(find.text('Budi Jamaah'), findsOneWidget);
      expect(find.textContaining('Umroh 9 Hari'), findsOneWidget);
      expect(find.textContaining('tanpa NIK, paspor, kontak, atau dokumen'), findsNWidgets(2));

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await _tapVisible(tester, find.text('Detail'));
      expect(find.text('Status: Terverifikasi'), findsOneWidget);
      expect(find.text('Tangguhkan Travel'), findsOneWidget);
      expect(find.textContaining('Pemilik: Hasan Owner'), findsWidgets);
    });

    testWidgets('Akun Travel menampilkan empty state saat belum ada Travel', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1200));
      final repository = _Stage2Repository(_testClient());
      await _pumpSection(
        tester,
        role: 'platform_admin',
        section: 'Pengguna',
        repository: repository,
      );
      expect(find.text('Belum ada akun Travel'), findsOneWidget);
      expect(find.text('Menampilkan 0 dari 0 akun Travel'), findsOneWidget);
    });

    testWidgets('Pembayaran travel: riwayat transaksi, pencarian, filter, aksi transfer', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 2200));
      final repository = _Stage2Repository(_testClient())
        ..payments = [
          {
            'id': 'p1',
            'amount': 1000000,
            'payment_method': 'transfer',
            'payment_type': 'installment',
            'payment_date': '2026-12-01',
            'status': 'pending',
            'bank_name': 'BSI',
            'reference_number': 'REF-001',
            'proof_file_path': 'proofs/p1.pdf',
            'jamaah': {
              'profiles': {'full_name': 'Ahmad Pending'},
            },
          },
          {
            'id': 'p2',
            'amount': 2000000,
            'payment_method': 'transfer',
            'payment_type': 'full',
            'payment_date': '2026-12-02',
            'status': 'verified',
            'bank_name': 'BRI',
            'reference_number': 'REF-002',
            'admin_notes': 'Sesuai mutasi',
            'jamaah': {
              'profiles': {'full_name': 'Siti Verified'},
            },
          },
          {
            'id': 'p3',
            'amount': 3000000,
            'payment_method': 'transfer',
            'payment_type': 'installment',
            'payment_date': '2026-12-03',
            'status': 'rejected',
            'bank_name': 'BNI',
            'reference_number': 'REF-003',
            'rejection_reason': 'Bukti buram',
            'jamaah': {
              'profiles': {'full_name': 'Rudi Rejected'},
            },
          },
          {
            'id': 'p4',
            'amount': 500000,
            'payment_method': 'cash',
            'payment_type': 'installment',
            'payment_date': '2026-12-04',
            'status': 'verified',
            'admin_notes': 'Diterima kasir',
            'jamaah': {
              'profiles': {'full_name': 'Ahmad Pending'},
            },
          },
        ]
        ..terms = [
          {
            'term_id': 'term-1',
            'jamaah_id': 'j1',
            'term_number': 1,
            'title': 'Termin 1',
            'target_amount': 4000000,
            'amount': 4000000,
            'verified_amount': 0,
            'pending_amount': 0,
            'remaining_amount': 1500000,
            'due_date': '2027-01-01',
            'status': 'cicilan',
          },
        ]
        ..billing = [
          {
            'jamaah_id': 'j1',
            'full_name': 'Ahmad Pending',
            'package_name': 'Umroh 9 Hari',
            'sisa_tagihan': 4000000,
          },
          {
            'jamaah_id': 'j2',
            'full_name': 'Siti Lunas',
            'package_name': 'Umroh 9 Hari',
            'sisa_tagihan': 0,
          },
        ];

      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Pembayaran',
        repository: repository,
      );

      expect(find.text('Riwayat Transaksi Keuangan'), findsOneWidget);
      expect(
        find.textContaining('Catatan seluruh pembayaran paket haji dan umroh'),
        findsOneWidget,
      );
      expect(find.text('1 menunggu verifikasi · 2 terverifikasi/lunas'), findsOneWidget);
      expect(find.text('Catat Pembayaran Cash'), findsOneWidget);
      expect(find.text('Verifikasi Pembayaran Transfer Bank'), findsOneWidget);
      expect(find.text('Menunggu Verifikasi'), findsOneWidget);
      expect(find.text('Terverifikasi'), findsNWidgets(2));
      expect(find.text('Ditolak'), findsOneWidget);
      expect(find.text('Rp 1.000.000'), findsOneWidget);
      expect(find.text('Rp 2.000.000'), findsOneWidget);
      expect(find.text('Rp 3.000.000'), findsOneWidget);
      expect(find.text('Rp 500.000'), findsOneWidget);
      expect(find.textContaining('Catatan: -'), findsOneWidget);
      expect(find.textContaining('Catatan: Sesuai mutasi'), findsOneWidget);
      expect(find.textContaining('Catatan: Sistem/Admin'), findsOneWidget);
      expect(find.textContaining('Tunai (Cash)'), findsOneWidget);
      expect(find.byTooltip('Verifikasi pembayaran'), findsOneWidget);
      expect(find.byTooltip('Tinjau bukti transfer'), findsOneWidget);
      expect(find.textContaining('Cicilan dan jatuh tempo'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('payment-search-field')),
        'siti',
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Menampilkan 1 dari 4 transaksi'),
        findsOneWidget,
      );
      expect(find.text('Rp 2.000.000'), findsOneWidget);
      expect(find.text('Rp 1.000.000'), findsNothing);

      await tester.enterText(
        find.byKey(const Key('payment-search-field')),
        '',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('payment-status-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Menunggu Verifikasi').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Menampilkan 1 dari 4 transaksi'),
        findsOneWidget,
      );
      expect(find.text('Rp 1.000.000'), findsOneWidget);
      expect(find.text('Rp 2.000.000'), findsNothing);
    });

    testWidgets('Catat Pembayaran Cash: cicilan, termin, bayar penuh, error, dan jamaah lunas', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1700));
      final repository = _Stage2Repository(_testClient())
        ..payments = const []
        ..terms = [
          {
            'term_id': 'term-1',
            'jamaah_id': 'j1',
            'term_number': 1,
            'title': 'Termin 1',
            'target_amount': 4000000,
            'amount': 4000000,
            'verified_amount': 0,
            'pending_amount': 0,
            'remaining_amount': 1500000,
            'due_date': '2027-01-01',
            'status': 'cicilan',
          },
        ]
        ..billing = [
          {
            'jamaah_id': 'j1',
            'full_name': 'Ahmad Pending',
            'package_name': 'Umroh 9 Hari',
            'sisa_tagihan': 4000000,
          },
          {
            'jamaah_id': 'j2',
            'full_name': 'Siti Lunas',
            'package_name': 'Umroh 9 Hari',
            'sisa_tagihan': 0,
          },
        ];

      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Pembayaran',
        repository: repository,
      );
      expect(find.text('Belum ada transaksi pembayaran.'), findsOneWidget);

      await _tapVisible(tester, find.byKey(const Key('open-cash-payment-sheet')));
      expect(find.text('Catat Pembayaran Tunai (Cash)'), findsOneWidget);
      expect(find.textContaining('Rule Pembayaran Cash'), findsOneWidget);
      expect(
        find.textContaining('Ahmad Pending (Umroh 9 Hari · Sisa: Rp 4.000.000)'),
        findsOneWidget,
      );

      await _enterVisible(
        tester,
        find.byKey(const Key('cash-amount-field')),
        '500000',
      );
      await _tapVisible(tester, find.byKey(const Key('cash-submit-button')));
      expect(repository.submittedCash?['jamaahId'], 'j1');
      expect(repository.submittedCash?['paymentType'], 'installment');
      expect(repository.submittedCash?['amount'], 500000);
      expect(repository.submittedCash?['installmentTermId'], isNull);
      expect(repository.submittedCash?['notes'], 'Pembayaran tunai di kantor biro');
      expect(
        repository.submittedCash?['paymentDate'],
        _dateOnly(DateTime.now()),
      );
      expect(
        find.text('Pembayaran tunai berhasil dicatat dan langsung terverifikasi.'),
        findsOneWidget,
      );

      // Alokasi termin mengisi nominal otomatis sesuai sisa kuota termin.
      await _tapVisible(tester, find.byKey(const Key('open-cash-payment-sheet')));
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('cash-term-j1-')),
      );
      await tester.tap(find.textContaining('Termin #1').last);
      await tester.pumpAndSettle();
      final amountField = tester.widget<TextField>(
        find.byKey(const Key('cash-amount-field')),
      );
      expect(amountField.controller?.text, '1500000');
      final notesField = tester.widget<TextField>(
        find.byKey(const Key('cash-notes-field')),
      );
      expect(notesField.controller?.text, contains('Pembayaran tunai Termin #1'));
      await _tapVisible(tester, find.byKey(const Key('cash-submit-button')));
      expect(repository.submittedCash?['installmentTermId'], 'term-1');
      expect(repository.submittedCash?['amount'], 1500000);

      // Nominal melebihi sisa tagihan ditolak di form.
      await _tapVisible(tester, find.byKey(const Key('open-cash-payment-sheet')));
      await _enterVisible(
        tester,
        find.byKey(const Key('cash-amount-field')),
        '999999999',
      );
      await _tapVisible(tester, find.byKey(const Key('cash-submit-button')));
      expect(
        find.textContaining('Nominal tidak valid. Sisa tagihan: Rp 4.000.000'),
        findsOneWidget,
      );
      expect(find.text('Catat Pembayaran Tunai (Cash)'), findsOneWidget);

      // Bayar penuh mengisi nominal otomatis dan sama dengan sisa tagihan.
      await _enterVisible(
        tester,
        find.byKey(const Key('cash-amount-field')),
        '100000',
      );
      await _tapVisible(tester, find.text('Bayar Penuh (Pelunasan Otomatis)'));
      final fullAmount = tester.widget<TextField>(
        find.byKey(const Key('cash-amount-field')),
      );
      expect(fullAmount.controller?.text, '4000000');
      expect(fullAmount.enabled, isFalse);
      await _tapVisible(tester, find.byKey(const Key('cash-submit-button')));
      expect(repository.submittedCash?['paymentType'], 'full');
      expect(repository.submittedCash?['amount'], 4000000);

      // Jamaah dengan sisa tagihan nol berstatus lunas dan tombol nonaktif.
      await _tapVisible(tester, find.byKey(const Key('open-cash-payment-sheet')));
      await _tapVisible(tester, find.byKey(const ValueKey('cash-jamaah-j1')));
      await tester.tap(find.textContaining('Siti Lunas').last);
      await tester.pumpAndSettle();
      expect(find.text('Jamaah ini sudah Lunas.'), findsOneWidget);
      final submitButton = tester.widget<FilledButton>(
        find.byKey(const Key('cash-submit-button')),
      );
      expect(submitButton.onPressed, isNull);
    });

    testWidgets('Catat Pembayaran Cash menampilkan empty state tanpa jamaah', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1200));
      final repository = _Stage2Repository(_testClient())
        ..payments = const []
        ..billing = const []
        ..terms = const [];
      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Pembayaran',
        repository: repository,
      );
      await _tapVisible(tester, find.byKey(const Key('open-cash-payment-sheet')));
      expect(find.text('Belum ada jamaah yang dapat dipilih'), findsOneWidget);
      final submitButton = tester.widget<FilledButton>(
        find.byKey(const Key('cash-submit-button')),
      );
      expect(submitButton.onPressed, isNull);
    });

    testWidgets('Profil & Verifikasi Travel: status, data, izin, hapus, ajukan verifikasi', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 3200));
      final repository = _Stage2Repository(_testClient())
        ..profileTravel = {
          'id': 'tr-1',
          'owner_profile_id': 'profile-1',
          'name': 'PT Safar Berkah',
          'slug': 'safar-berkah',
          'ppiu_number': 'U.123',
          'pihk_number': null,
          'phone': '0812345',
          'email': 'info@safar.id',
          'address': 'Jl. Merdeka 1',
          'description': 'Biro terpercaya',
          'logo_path': 'tr-1/logo_1.png',
          'legal_doc_path': 'tr-1/legal_1.pdf',
          'verification_status': 'draft',
          'rejection_reason': null,
        }
        ..profileLicenses = [
          {
            'id': 'l1',
            'license_type': 'PPIU',
            'license_number': 'U.111',
            'issued_at': '2026-01-01',
            'expires_at': '2027-01-01',
            'document_path': 'tr-1/licenses/ppiu_1.pdf',
            'status': 'pending',
          },
          {
            'id': 'l2',
            'license_type': 'PPIU',
            'license_number': 'U.222',
            'issued_at': '2026-01-01',
            'expires_at': '2027-01-01',
            'document_path': 'tr-1/licenses/ppiu_2.pdf',
            'status': 'verified',
          },
          {
            'id': 'l3',
            'license_type': 'PIHK',
            'license_number': 'HK.333',
            'expires_at': '2027-01-01',
            'document_path': 'tr-1/licenses/pihk_3.pdf',
            'status': 'rejected',
            'rejection_reason': 'Dokumen buram',
          },
          {
            'id': 'l4',
            'license_type': 'PPIU',
            'license_number': 'U.444',
            'expires_at': '2026-01-01',
            'document_path': 'tr-1/licenses/ppiu_4.pdf',
            'status': 'expired',
          },
        ];

      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Profil',
        repository: repository,
      );

      expect(find.text('Profil & Verifikasi Travel'), findsOneWidget);
      expect(find.textContaining('portal web SAFAR'), findsOneWidget);
      expect(find.text('Draft (Belum Diajukan)'), findsOneWidget);
      expect(find.text('Simpan Profil'), findsOneWidget);
      expect(find.text('Ajukan Verifikasi'), findsOneWidget);
      final nameField = tester.widget<TextField>(
        find.byKey(const Key('travel-name-field')),
      );
      expect(nameField.controller?.text, 'PT Safar Berkah');
      expect(find.text('Dokumen Legalitas Terunggah'), findsOneWidget);
      expect(find.byKey(const Key('travel-view-legal')), findsOneWidget);
      expect(find.byKey(const Key('travel-logo-preview')), findsOneWidget);
      expect(find.text('Menunggu Verifikasi'), findsOneWidget);
      expect(find.text('Terverifikasi'), findsOneWidget);
      expect(find.text('Ditolak'), findsOneWidget);
      expect(find.text('Kedaluwarsa'), findsOneWidget);
      expect(find.textContaining('Dokumen buram'), findsOneWidget);
      expect(find.byKey(const ValueKey('delete-license-l1')), findsOneWidget);
      expect(find.byKey(const ValueKey('delete-license-l2')), findsNothing);
      expect(find.byKey(const ValueKey('delete-license-l3')), findsOneWidget);
      expect(find.byKey(const ValueKey('delete-license-l4')), findsOneWidget);
      expect(find.text('Belum ada izin yang diajukan.'), findsNothing);

      await _tapVisible(tester, find.byKey(const ValueKey('delete-license-l1')));
      expect(find.text('Hapus pengajuan izin?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await tester.pumpAndSettle();
      expect(repository.deletedLicenseId, 'l1');
      expect(find.byKey(const ValueKey('delete-license-l1')), findsNothing);
      expect(find.textContaining('U.111'), findsNothing);
      expect(find.text('Menunggu Verifikasi'), findsNothing);

      await _tapVisible(tester, find.byKey(const Key('travel-submit-verification')));
      expect(repository.submitVerificationCalls, 1);
      expect(find.text('Menunggu Verifikasi Kemenhaj/Kemenag'), findsOneWidget);
      expect(find.text('Ajukan Verifikasi'), findsNothing);
      expect(find.text('Pengajuan verifikasi berhasil dikirim.'), findsOneWidget);
    });

    testWidgets('Profil Travel dapat memperbarui data biro dan menolak nama kosong', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 3200));
      final repository = _Stage2Repository(_testClient())
        ..profileTravel = {
          'id': 'tr-1',
          'name': 'PT Safar Lama',
          'slug': 'safar-lama',
          'phone': '0812345',
          'address': 'Jl. Lama 1',
          'verification_status': 'verified',
          'legal_doc_path': 'tr-1/legal_1.pdf',
        };

      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Profil',
        repository: repository,
      );
      expect(find.text('Terverifikasi Resmi'), findsOneWidget);
      expect(find.text('Ajukan Verifikasi'), findsNothing);

      await _enterVisible(
        tester,
        find.byKey(const Key('travel-name-field')),
        'A',
      );
      await _tapVisible(tester, find.byKey(const Key('travel-save-profile')));
      expect(
        find.text('Nama biro perjalanan wajib diisi minimal 2 karakter.'),
        findsOneWidget,
      );
      expect(repository.updatedTravelPayload, isNull);

      await _enterVisible(
        tester,
        find.byKey(const Key('travel-name-field')),
        '  PT Safar Baru  ',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('travel-email-field')),
        '  INFO@SAFAR.ID ',
      );
      await _tapVisible(tester, find.byKey(const Key('travel-save-profile')));
      final payload = repository.updatedTravelPayload!;
      expect(payload['name'], 'PT Safar Baru');
      expect(payload['email'], 'info@safar.id');
      expect(payload.containsKey('verification_status'), isFalse);
      expect(payload.containsKey('owner_profile_id'), isFalse);
      expect(payload.containsKey('logo_path'), isFalse);
      expect(payload.containsKey('legal_doc_path'), isFalse);
      expect(find.text('Profil Travel berhasil diperbarui.'), findsOneWidget);
      final nameField = tester.widget<TextField>(
        find.byKey(const Key('travel-name-field')),
      );
      expect(nameField.controller?.text, 'PT Safar Baru');
    });

    testWidgets('Profil Travel tanpa data tetap menampilkan form create', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 3200));
      final repository = _Stage2Repository(_testClient());

      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Profil',
        repository: repository,
      );
      expect(
        find.textContaining('Profil biro perjalanan Anda belum dibuat'),
        findsOneWidget,
      );
      expect(find.textContaining('portal web SAFAR'), findsOneWidget);
      expect(find.text('Draft (Belum Diajukan)'), findsOneWidget);
      expect(find.text('Ajukan Verifikasi'), findsNothing);
      expect(find.text('Belum ada izin yang diajukan.'), findsOneWidget);
      expect(find.text('Simpan Profil'), findsOneWidget);
      final uploadLogo = tester.widget<OutlinedButton>(
        find.byKey(const Key('travel-upload-logo')),
      );
      expect(uploadLogo.onPressed, isNull);
      final submitLicense = tester.widget<FilledButton>(
        find.byKey(const Key('license-submit-button')),
      );
      expect(submitLicense.onPressed, isNull);

      await _tapVisible(tester, find.byKey(const Key('travel-save-profile')));
      expect(
        find.text('Nama biro perjalanan wajib diisi minimal 2 karakter.'),
        findsOneWidget,
      );
      expect(repository.createdTravelPayload, isNull);

      await _enterVisible(
        tester,
        find.byKey(const Key('travel-name-field')),
        'PT Safar Baru',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('travel-phone-field')),
        '081234567890',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('travel-address-field')),
        'Jl. Merdeka 1',
      );
      await _tapVisible(tester, find.byKey(const Key('travel-save-profile')));
      final payload = repository.createdTravelPayload!;
      expect(payload['name'], 'PT Safar Baru');
      expect(payload['phone'], '081234567890');
      expect(payload['address'], 'Jl. Merdeka 1');
      expect(payload.containsKey('owner_profile_id'), isFalse);
      expect(payload.containsKey('verification_status'), isFalse);
      expect(find.text('Profil Travel berhasil dibuat.'), findsOneWidget);
      expect(find.text('Draft (Belum Diajukan)'), findsOneWidget);
      expect(find.text('Ajukan Verifikasi'), findsOneWidget);
      final uploadLogoAfter = tester.widget<OutlinedButton>(
        find.byKey(const Key('travel-upload-logo')),
      );
      expect(uploadLogoAfter.onPressed, isNotNull);
    });

    testWidgets('Profil Travel menampilkan penolakan, suspended, dan validasi izin', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 3200));
      final repository = _Stage2Repository(_testClient())
        ..profileTravel = {
          'id': 'tr-1',
          'name': 'PT Safar Ditolak',
          'phone': '0812345',
          'address': 'Jl. Merdeka 1',
          'legal_doc_path': 'tr-1/legal_1.pdf',
          'verification_status': 'rejected',
          'rejection_reason': 'Nama biro tidak sesuai akta',
        };

      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Profil',
        repository: repository,
      );
      expect(find.text('Pengajuan Ditolak — Perlu Perbaikan'), findsOneWidget);
      expect(
        find.text('Alasan Penolakan dari Verifikator Kemenhaj/Kemenag:'),
        findsOneWidget,
      );
      expect(find.text('Nama biro tidak sesuai akta'), findsOneWidget);
      expect(find.text('Ajukan Verifikasi'), findsOneWidget);

      // Validasi tanggal izin dan dokumen wajib dipilih sebelum memanggil repo.
      await _enterVisible(
        tester,
        find.byKey(const Key('license-number-field')),
        'U.999',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('license-expires-field')),
        '2020-01-01',
      );
      await _tapVisible(tester, find.byKey(const Key('license-submit-button')));
      expect(find.textContaining('melewati masa berlaku'), findsNothing);
      expect(
        find.text('Tanggal kedaluwarsa izin harus setelah hari ini.'),
        findsOneWidget,
      );
      expect(repository.submittedLicense, isNull);

      await _enterVisible(
        tester,
        find.byKey(const Key('license-expires-field')),
        '2028-01-01',
      );
      await _tapVisible(tester, find.byKey(const Key('license-submit-button')));
      expect(find.text('Dokumen izin wajib dipilih.'), findsOneWidget);
      expect(repository.submittedLicense, isNull);

      // Status suspended menonaktifkan pengajuan verifikasi.
      repository.profileTravel = {
        ...repository.profileTravel!,
        'verification_status': 'suspended',
      };
      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Profil',
        repository: repository,
      );
      expect(find.text('Dinonaktifkan (Suspended)'), findsOneWidget);
      expect(
        find.textContaining('Akun Travel Anda sedang dalam status'),
        findsOneWidget,
      );
      expect(find.text('Ajukan Verifikasi'), findsNothing);

      // Draft tanpa dokumen legalitas gagal diajukan dan menampilkan error.
      repository.profileTravel = {
        ...repository.profileTravel!,
        'verification_status': 'draft',
        'legal_doc_path': null,
        'rejection_reason': null,
      };
      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Profil',
        repository: repository,
      );
      await _tapVisible(tester, find.byKey(const Key('travel-submit-verification')));
      expect(repository.submitVerificationCalls, 1);
      expect(
        find.text(
          'Dokumen legalitas (PPIU/PIHK) wajib diunggah sebelum mengajukan verifikasi.',
        ),
        findsOneWidget,
      );
      expect(find.text('Draft (Belum Diajukan)'), findsOneWidget);
    });

    testWidgets('Marketplace jamaah: direktori Travel, pencarian, dan paket per Travel', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 2600));
      final repository = _Stage2Repository(_testClient())
        ..packages = [
          {
            'id': 'pkg-a',
            'travel_id': 'tr-a',
            'travel_name': 'Nusantara Wisata',
            'name': 'Paket Nusantara 9 Hari',
            'type': 'Umroh Reguler',
            'price': 27500000,
            'departure_date': '2027-01-10',
            'return_date': '2027-01-19',
            'duration': 9,
            'quota': 40,
            'seats_left': 12,
            'is_published': true,
          },
          {
            'id': 'pkg-b',
            'travel_id': 'tr-b',
            'travel_name': 'Berkah Mandiri',
            'name': 'Paket Berkah Haji',
            'type': 'Haji Khusus',
            'price': 45000000,
            'departure_date': '2027-02-10',
            'return_date': '2027-02-25',
            'duration': 15,
            'quota': 30,
            'seats_left': 5,
            'is_published': true,
          },
        ]
        ..travelsMarket = [
          {
            'id': 'tr-b',
            'name': 'Berkah Mandiri',
            'slug': 'berkah-mandiri',
            'description': null,
            'address': null,
            'logo_path': null,
            'ppiu_number': null,
            'pihk_number': null,
            'published_package_count': 2,
            'average_rating': 0,
            'review_count': 0,
          },
          {
            'id': 'tr-a',
            'name': 'Nusantara Wisata',
            'slug': 'nusantara-wisata',
            'description': 'Melayani umroh',
            'address': 'Jakarta',
            'logo_path': null,
            'ppiu_number': 'U.123',
            'pihk_number': null,
            'published_package_count': 1,
            'average_rating': 4.8,
            'review_count': 12,
          },
        ];

      await _pumpSection(
        tester,
        role: 'jamaah',
        section: 'Paket',
        repository: repository,
      );

      expect(find.text('Paket Perjalanan'), findsOneWidget);
      expect(find.text('Belum ada paket terpilih'), findsOneWidget);
      expect(find.text('Marketplace Travel Haji & Umrah'), findsOneWidget);
      expect(
        find.textContaining('Pilih Travel terverifikasi terlebih dahulu'),
        findsOneWidget,
      );
      expect(find.text('Travel Terverifikasi'), findsNWidgets(2));
      expect(find.text('Melayani umroh'), findsOneWidget);
      expect(find.text('Deskripsi Travel belum tersedia.'), findsOneWidget);
      expect(find.text('Jakarta'), findsOneWidget);
      expect(find.text('Alamat belum tersedia'), findsOneWidget);
      expect(find.text('PPIU: U.123'), findsOneWidget);
      expect(find.text('Belum tersedia'), findsOneWidget);
      expect(find.text('4.8 (12 ulasan)'), findsOneWidget);
      expect(find.text('1 paket'), findsOneWidget);
      expect(find.text('2 paket'), findsOneWidget);
      expect(find.text('Jelajahi paket'), findsNothing);
      expect(find.text('Paket Nusantara 9 Hari'), findsNothing);
      expect(find.text('Paket Berkah Haji'), findsNothing);

      // Urut nama ASC: Berkah Mandiri lebih dulu dari Nusantara Wisata.
      final firstNamePosition = tester.getTopLeft(find.text('Berkah Mandiri').first).dy;
      final secondNamePosition = tester
          .getTopLeft(find.text('Nusantara Wisata').first)
          .dy;
      expect(firstNamePosition, lessThan(secondNamePosition));

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('marketplace-view-packages-tr-a')),
      );
      expect(find.text('Paket dari Nusantara Wisata'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('marketplace-selected-travel-tr-a')),
        findsOneWidget,
      );
      expect(find.text('Paket Nusantara 9 Hari'), findsOneWidget);
      expect(find.text('Paket Berkah Haji'), findsNothing);
      expect(find.text('Kembali ke daftar Travel'), findsOneWidget);
      expect(find.byKey(const Key('marketplace-travel-search')), findsNothing);

      await _tapVisible(tester, find.byKey(const Key('marketplace-back-to-travels')));
      expect(find.text('Marketplace Travel Haji & Umrah'), findsOneWidget);
      expect(find.text('Paket Nusantara 9 Hari'), findsNothing);
      expect(find.text('Paket Berkah Haji'), findsNothing);
      expect(find.byKey(const Key('marketplace-travel-search')), findsOneWidget);

      await _enterVisible(
        tester,
        find.byKey(const Key('marketplace-travel-search')),
        'berkah',
      );
      expect(find.text('Melayani umroh'), findsNothing);
      expect(find.text('Deskripsi Travel belum tersedia.'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('marketplace-view-packages-tr-a')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('marketplace-view-packages-tr-b')),
        findsOneWidget,
      );

      await _enterVisible(
        tester,
        find.byKey(const Key('marketplace-travel-search')),
        'tidak-ada',
      );
      expect(find.text('Tidak Ada Travel yang Cocok'), findsOneWidget);
      expect(
        find.text('Ubah kata kunci pencarian untuk melihat Travel lainnya.'),
        findsOneWidget,
      );
    });

    testWidgets('Marketplace tidak tampil saat direktori Travel kosong', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1600));
      final repository = _Stage2Repository(_testClient())
        ..packages = [
          {
            'id': 'pkg-a',
            'name': 'Paket Umroh Saja',
            'travel_name': 'Travel Uji',
            'price': 27000000,
            'is_published': true,
            'seats_left': 5,
          },
        ]
        ..travelsMarket = const [];

      await _pumpSection(
        tester,
        role: 'jamaah',
        section: 'Paket',
        repository: repository,
      );
      expect(find.text('Marketplace Travel Haji & Umrah'), findsNothing);
      expect(find.text('Jelajahi paket'), findsOneWidget);
      expect(find.text('Paket Umroh Saja'), findsOneWidget);
    });
  });
}
