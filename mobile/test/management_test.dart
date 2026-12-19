import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/auth/auth_controller.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/validation/management_payload.dart';
import 'package:mobile/data/repositories/safar_repository.dart';
import 'package:mobile/pages/role_shell.dart';
import 'package:mobile/pages/section_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _packageInput({
  String name = 'Umrah Reguler 2027',
  String type = 'Umrah Reguler',
  String price = '35000000',
  String departure = '2027-01-10',
  String returnDate = '2027-01-21',
  String duration = '12',
  String quota = '40',
  String description = 'Paket uji',
}) => {
  'name': name,
  'type': type,
  'price': price,
  'departure_date': departure,
  'return_date': returnDate,
  'duration': duration,
  'quota': quota,
  'description': description,
  'is_published': false,
};

Map<String, dynamic> _jamaahInput() => {
  'nik': '3201123456780001',
  'passport_number': 'A1234567',
  'gender': 'Laki-laki',
  'phone': '081234567890',
  'address': 'Jl. Merpati No. 12',
  'birth_date': '1990-05-15',
  'package_id': 'pkg-1',
  'status': 'Dokumen Diproses',
};

void main() {
  group('validasi payload pengelolaan', () {
    test('paket baru selalu draft dan memetakan kategori dari tipe', () {
      final payload = sanitizePackagePayload({
        ..._packageInput(type: 'Haji Khusus Plus'),
        'is_published': true,
        'travel_id': 'travel-stolen',
        'id': 'id-stolen',
        'slug': 'slug-stolen',
        'moderation_status': 'approved',
        'category': 'umrah',
      }, isCreate: true);

      expect(payload, {
        'name': 'Umrah Reguler 2027',
        'type': 'Haji Khusus Plus',
        'price': 35000000,
        'departure_date': '2027-01-10',
        'return_date': '2027-01-21',
        'duration': 12,
        'quota': 40,
        'description': 'Paket uji',
        'is_published': false,
        'category': 'haji_khusus',
      });
      expect(payload.containsKey('travel_id'), isFalse);
      expect(payload.containsKey('moderation_status'), isFalse);
    });

    test('pembaruan paket tidak mengirim field kepemilikan atau moderasi', () {
      final payload = sanitizePackagePayload({
        ..._packageInput(type: 'Umroh'),
        'is_published': true,
        'travel_id': 'travel-stolen',
        'moderation_status': 'approved',
        'category': 'haji_khusus',
      });

      expect(payload['is_published'], isTrue);
      expect(payload.containsKey('travel_id'), isFalse);
      expect(payload.containsKey('moderation_status'), isFalse);
      expect(payload.containsKey('category'), isFalse);
      expect(payload.containsKey('slug'), isFalse);
    });

    test('paket menolak harga, kuota, tanggal, dan durasi tidak valid', () {
      expect(
        () => sanitizePackagePayload({..._packageInput(), 'name': '  '}),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'Nama paket tidak boleh kosong.',
          ),
        ),
      );
      expect(
        () => sanitizePackagePayload({..._packageInput(), 'price': '0'}),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizePackagePayload({..._packageInput(), 'quota': '2.5'}),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizePackagePayload({..._packageInput(), 'quota': '0'}),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizePackagePayload({..._packageInput(), 'duration': '0'}),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizePackagePayload({
          ..._packageInput(),
          'return_date': '2027-01-09',
        }),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizePackagePayload({
          ..._packageInput(),
          'departure_date': '2027-02-30',
        }),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizePackagePayload(
          {..._packageInput(), 'quota': '10'},
          registeredCount: 12,
        ),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            contains('12 jamaah'),
          ),
        ),
      );
      expect(
        sanitizePackagePayload(
          {..._packageInput(), 'quota': '12'},
          registeredCount: 12,
        )['quota'],
        12,
      );
    });

    test('jadwal menormalisasi waktu dan menolak paket tenant lain', () {
      final payload = sanitizeSchedulePayload(
        {
          'package_id': 'pkg-1',
          'date': '2027-01-11',
          'time': '9:05',
          'activity': 'Manasik',
          'location': 'Masjid Agung',
          'description': 'Bawa buku manasik',
          'travel_id': 'travel-stolen',
          'id': 'schedule-stolen',
        },
        allowedPackageIds: ['pkg-1'],
      );
      expect(payload, {
        'package_id': 'pkg-1',
        'date': '2027-01-11',
        'time': '09:05:00',
        'activity': 'Manasik',
        'location': 'Masjid Agung',
        'description': 'Bawa buku manasik',
      });
      expect(payload.containsKey('travel_id'), isFalse);
      expect(
        () => sanitizeSchedulePayload(
          {
            'package_id': 'pkg-lain',
            'date': '2027-01-11',
            'time': '08:00',
            'activity': 'Manasik',
            'location': 'Masjid Agung',
          },
          allowedPackageIds: ['pkg-1'],
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizeSchedulePayload(
          {
            'package_id': 'pkg-1',
            'date': '2027-01-11',
            'time': '25:00',
            'activity': 'Manasik',
            'location': 'Masjid Agung',
          },
          allowedPackageIds: ['pkg-1'],
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizeSchedulePayload(
          {
            'package_id': 'pkg-1',
            'date': '2027-01-11',
            'time': '08:00',
            'activity': '',
            'location': 'Masjid Agung',
          },
          allowedPackageIds: ['pkg-1'],
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizeSchedulePayload(
          {
            'package_id': 'pkg-1',
            'date': '2027-01-11',
            'time': '08:00',
            'activity': 'Manasik',
            'location': '',
          },
          allowedPackageIds: ['pkg-1'],
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('jamaah Travel hanya mengirim field administratif tervalidasi', () {
      final payload = sanitizeJamaahManagementPayload({
        ..._jamaahInput(),
        'id': 'jamaah-id',
        'profile_id': 'profile-stolen',
        'travel_id': 'travel-stolen',
        'role': 'platform_admin',
        'nik': '3201123456780001',
        'passport_number': '',
      });
      expect(payload, {
        'nik': '3201123456780001',
        'passport_number': null,
        'gender': 'Laki-laki',
        'phone': '081234567890',
        'address': 'Jl. Merpati No. 12',
        'birth_date': '1990-05-15',
        'package_id': 'pkg-1',
        'status': 'Dokumen Diproses',
      });
      expect(payload.containsKey('id'), isFalse);
      expect(payload.containsKey('profile_id'), isFalse);
      expect(payload.containsKey('travel_id'), isFalse);

      expect(
        () => sanitizeJamaahManagementPayload({..._jamaahInput(), 'package_id': ''}),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizeJamaahManagementPayload({..._jamaahInput(), 'nik': '123'}),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizeJamaahManagementPayload({
          ..._jamaahInput(),
          'status': 'Verified',
        }),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizeJamaahManagementPayload({..._jamaahInput(), 'gender': 'X'}),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizeJamaahManagementPayload({..._jamaahInput(), 'phone': '12'}),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizeJamaahManagementPayload({
          ..._jamaahInput(),
          'address': '',
        }),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => sanitizeJamaahManagementPayload({
          ..._jamaahInput(),
          'birth_date': '2099-01-01',
        }),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('penangguhan hanya untuk Travel verified dan alasan wajib', () {
      expect(validateSuspendTravel('verified', 'Indikasi pelanggaran izin'), isNull);
      expect(validateSuspendTravel('pending', 'Alasan'), isNotNull);
      expect(validateSuspendTravel('rejected', 'Alasan'), isNotNull);
      expect(validateSuspendTravel('suspended', 'Alasan'), isNotNull);
      expect(validateSuspendTravel('draft', 'Alasan'), isNotNull);
      expect(validateSuspendTravel(null, 'Alasan'), isNotNull);
      expect(validateSuspendTravel('verified', '   '), isNotNull);
    });
  });

  group('UI pengelolaan Travel', () {
    testWidgets('Travel dapat membuka form paket, edit, dan menghapus paket', (
      tester,
    ) async {
      _usePhoneViewport(tester);
      final repository = _ManagementRepository();
      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Paket',
        repository: repository,
      );

      expect(find.text('Paket Travel'), findsOneWidget);
      expect(find.text('Tambah paket'), findsOneWidget);
      expect(find.text('Paket Uji Travel'), findsOneWidget);
      expect(find.text('Belum dipublikasikan'), findsOneWidget);
      expect(find.textContaining('Moderasi: draft'), findsOneWidget);

      await tester.tap(find.text('Tambah paket'));
      await tester.pumpAndSettle();
      expect(find.text('Simpan paket'), findsOneWidget);
      expect(find.text('Tambah paket'), findsWidgets);

      await tester.tap(find.text('Simpan paket'));
      await tester.pumpAndSettle();
      expect(find.text('Nama paket tidak boleh kosong.'), findsOneWidget);
      expect(repository.lastPackagePayload, isNull);

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Paket Uji Travel'));
      await tester.pumpAndSettle();
      expect(find.text('Edit paket'), findsOneWidget);
      expect(find.text('Dipublikasikan'), findsOneWidget);
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();
      expect(repository.lastPackagePayload?['name'], 'Paket Uji Travel');
      expect(repository.lastPackagePayload?.containsKey('travel_id'), isFalse);
      expect(
        repository.lastPackagePayload?.containsKey('moderation_status'),
        isFalse,
      );
      expect(find.text('Paket berhasil diperbarui.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Hapus paket'));
      await tester.pumpAndSettle();
      expect(find.textContaining('menghapus paket'), findsOneWidget);
      await tester.tap(find.text('Konfirmasi'));
      await tester.pumpAndSettle();
      expect(repository.deletedPackageId, 'pkg-1');
      expect(find.text('Paket berhasil dihapus.'), findsOneWidget);
    });

    testWidgets('Travel dapat mengelola jadwal paket miliknya', (tester) async {
      _usePhoneViewport(tester);
      final repository = _ManagementRepository();
      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Jadwal',
        repository: repository,
      );

      expect(find.text('Jadwal kegiatan'), findsOneWidget);
      expect(find.text('Tambah jadwal'), findsOneWidget);
      expect(find.text('Manasik Awal'), findsOneWidget);
      expect(find.textContaining('08:30'), findsOneWidget);

      await tester.tap(find.text('Tambah jadwal'));
      await tester.pumpAndSettle();
      expect(find.text('Simpan jadwal'), findsOneWidget);
      await tester.tap(find.text('Simpan jadwal'));
      await tester.pumpAndSettle();
      expect(find.text('Nama kegiatan wajib diisi.'), findsOneWidget);
      expect(repository.lastSchedulePayload, isNull);
      await tester.enterText(find.byType(TextFormField).at(0), 'Manasik Baru');
      await tester.enterText(find.byType(TextFormField).at(3), 'Masjid Raya');
      await tester.tap(find.text('Simpan jadwal'));
      await tester.pumpAndSettle();
      expect(repository.lastSchedulePayload, {
        'package_id': 'pkg-1',
        'date': repository.lastSchedulePayload?['date'],
        'time': '08:00:00',
        'activity': 'Manasik Baru',
        'location': 'Masjid Raya',
        'description': null,
      });
      expect(
        repository.lastSchedulePayload?.containsKey('travel_id'),
        isFalse,
      );
      expect(find.text('Jadwal kegiatan berhasil ditambahkan.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Manasik Awal'));
      await tester.pumpAndSettle();
      expect(find.text('Edit jadwal'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Hapus jadwal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfirmasi'));
      await tester.pumpAndSettle();
      expect(repository.deletedScheduleId, 'sch-1');
      expect(find.text('Jadwal berhasil dihapus.'), findsOneWidget);
    });

    testWidgets('Travel dapat memperbarui dan menghapus data jamaah', (
      tester,
    ) async {
      _usePhoneViewport(tester);
      final repository = _ManagementRepository();
      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Jamaah',
        repository: repository,
      );

      expect(find.text('Jamaah terdaftar'), findsOneWidget);
      expect(find.text('Budi Jamaah'), findsOneWidget);
      expect(find.text('Dokumen Diproses'), findsOneWidget);
      expect(find.textContaining('Paket Uji Travel'), findsOneWidget);

      await tester.tap(find.text('Budi Jamaah'));
      await tester.pumpAndSettle();
      expect(find.text('Kelola jamaah'), findsOneWidget);
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();
      expect(repository.lastJamaahId, 'jamaah-1');
      expect(repository.lastJamaahPayload?['package_id'], 'pkg-1');
      expect(repository.lastJamaahPayload?['status'], 'Dokumen Diproses');
      expect(repository.lastJamaahPayload?.containsKey('profile_id'), isFalse);
      expect(repository.lastJamaahPayload?.containsKey('travel_id'), isFalse);
      expect(repository.lastJamaahPayload?.containsKey('id'), isFalse);
      expect(find.text('Data jamaah berhasil diperbarui.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Hapus jamaah'));
      await tester.pumpAndSettle();
      expect(find.textContaining('menghapus data jamaah'), findsOneWidget);
      await tester.tap(find.text('Konfirmasi'));
      await tester.pumpAndSettle();
      expect(repository.deletedJamaahId, 'jamaah-1');
      expect(find.text('Data jamaah berhasil dihapus.'), findsOneWidget);
    });

    testWidgets('Travel tanpa paket diarahkan membuat paket lebih dahulu', (
      tester,
    ) async {
      _usePhoneViewport(tester);
      final repository = _ManagementRepository()..packages.clear();
      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Jadwal',
        repository: repository,
      );

      expect(
        find.textContaining('Buat paket perjalanan terlebih dahulu'),
        findsOneWidget,
      );
    });
  });

  group('UI moderasi Platform Admin', () {
    testWidgets('Platform Admin memoderasi publikasi paket dengan konfirmasi', (
      tester,
    ) async {
      _usePhoneViewport(tester);
      final repository = _ManagementRepository();
      await _pumpSection(
        tester,
        role: 'platform_admin',
        section: 'Paket',
        repository: repository,
      );

      expect(find.text('Moderasi paket'), findsOneWidget);
      expect(find.text('Paket Uji Travel'), findsOneWidget);
      expect(find.textContaining('Travel Uji Terverifikasi'), findsOneWidget);
      expect(find.text('Publikasikan'), findsOneWidget);

      await tester.tap(find.text('Publikasikan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('mempublikasikan paket'), findsOneWidget);
      await tester.tap(find.text('Konfirmasi'));
      await tester.pumpAndSettle();
      expect(repository.publicationCalls, [
        {'packageId': 'pkg-1', 'isPublished': true},
      ]);
      expect(find.text('Paket berhasil dipublikasikan.'), findsOneWidget);
      expect(find.text('Sembunyikan'), findsOneWidget);
    });

    testWidgets('Platform Admin menangguhkan Travel verified dengan alasan wajib', (
      tester,
    ) async {
      _usePhoneViewport(tester);
      final repository = _ManagementRepository();
      await _pumpSection(
        tester,
        role: 'platform_admin',
        section: 'Travel',
        repository: repository,
      );

      expect(find.text('Travel Uji Terverifikasi'), findsOneWidget);
      expect(find.text('Travel Menunggu Verifikasi'), findsOneWidget);
      expect(find.text('Tangguhkan'), findsOneWidget);

      await tester.tap(find.text('Tangguhkan'));
      await tester.pumpAndSettle();
      expect(find.text('Tangguhkan Travel'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Tangguhkan'));
      await tester.pumpAndSettle();
      expect(find.text('Alasan penangguhan wajib diisi.'), findsOneWidget);
      expect(repository.suspendCalls, isEmpty);

      await tester.enterText(find.byType(TextField), 'Indikasi pelanggaran');
      await tester.tap(find.widgetWithText(FilledButton, 'Tangguhkan'));
      await tester.pumpAndSettle();
      expect(repository.suspendCalls, [
        {
          'travelId': 'travel-verified',
          'reason': 'Indikasi pelanggaran',
        },
      ]);
      expect(find.text('Travel berhasil ditangguhkan.'), findsOneWidget);
      expect(find.text('Tangguhkan'), findsNothing);
    });

    testWidgets('navigasi Platform Admin menyediakan tab Paket', (tester) async {
      _usePhoneViewport(tester);
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-publishable-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final authController = AuthController(client);
      addTearDown(authController.dispose);
      final repository = _ManagementRepository(client);

      await tester.pumpWidget(
        MaterialApp(
          home: RoleShell(
            authController: authController,
            repository: repository,
            profile: const {
              'id': 'admin-profile',
              'full_name': 'Admin Platform',
              'role': 'platform_admin',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.card_travel_outlined).last);
      await tester.pumpAndSettle();
      expect(find.text('Moderasi paket'), findsOneWidget);
      expect(find.text('Paket Uji Travel'), findsOneWidget);
    });
  });
}

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpSection(
  WidgetTester tester, {
  required String role,
  required String section,
  required _ManagementRepository repository,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SectionPage(
          role: role,
          profile: {
            'id': role == 'travel' ? 'travel-profile' : 'admin-profile',
            'full_name': role == 'travel' ? 'Travel Uji' : 'Admin Platform',
            'role': role,
          },
          section: section,
          repository: repository,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _ManagementRepository extends SafarRepository {
  _ManagementRepository([SupabaseClient? client])
    : super(
        client ??
            SupabaseClient(
              'https://example.supabase.co',
              'test-publishable-key',
              authOptions: const AuthClientOptions(autoRefreshToken: false),
            ),
      );

  final List<Map<String, dynamic>> packages = [
    {
      'id': 'pkg-1',
      'name': 'Paket Uji Travel',
      'type': 'Umrah Reguler',
      'price': 35000000,
      'quota': 40,
      'departure_date': '2027-01-10',
      'return_date': '2027-01-21',
      'duration': 12,
      'description': 'Paket uji',
      'is_published': false,
      'moderation_status': 'draft',
      'travel': {
        'id': 'travel-verified',
        'name': 'Travel Uji Terverifikasi',
        'slug': 'travel-uji',
        'verification_status': 'verified',
      },
    },
  ];

  final List<Map<String, dynamic>> schedules = [
    {
      'id': 'sch-1',
      'package_id': 'pkg-1',
      'date': '2027-01-11',
      'time': '08:30:00',
      'activity': 'Manasik Awal',
      'location': 'Masjid Agung',
      'description': 'Kumpul pukul 08.00',
      'packages': {'id': 'pkg-1', 'name': 'Paket Uji Travel'},
    },
  ];

  final List<Map<String, dynamic>> jamaah = [
    {
      'id': 'jamaah-1',
      'profile_id': 'jamaah-profile',
      'travel_id': 'travel-verified',
      'nik': '3201123456780001',
      'passport_number': 'A1234567',
      'gender': 'Laki-laki',
      'phone': '081234567890',
      'address': 'Jl. Merpati No. 12',
      'birth_date': '1990-05-15',
      'status': 'Dokumen Diproses',
      'package_id': 'pkg-1',
      'profiles': {'full_name': 'Budi Jamaah'},
      'packages': {
        'name': 'Paket Uji Travel',
        'departure_date': '2027-01-10',
        'return_date': '2027-01-21',
      },
    },
  ];

  final List<Map<String, dynamic>> travels = [
    {
      'id': 'travel-verified',
      'name': 'Travel Uji Terverifikasi',
      'verification_status': 'verified',
      'address': 'Jakarta',
      'phone': '021123456',
      'email': 'travel@example.com',
    },
    {
      'id': 'travel-pending',
      'name': 'Travel Menunggu Verifikasi',
      'verification_status': 'pending',
      'address': 'Bandung',
      'phone': '022123456',
      'email': 'pending@example.com',
    },
  ];

  int _packageId = 2;

  Map<String, dynamic>? lastPackagePayload;
  String? deletedPackageId;
  Map<String, dynamic>? lastSchedulePayload;
  String? deletedScheduleId;
  String? lastJamaahId;
  Map<String, dynamic>? lastJamaahPayload;
  String? deletedJamaahId;
  final List<Map<String, dynamic>> publicationCalls = [];
  final List<Map<String, dynamic>> suspendCalls = [];

  @override
  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async {
    switch (section) {
      case 'Paket':
        return {
          'summary': const {},
          'items': packages.map((item) => Map<String, dynamic>.from(item)).toList(),
        };
      case 'Jadwal':
        return {
          'summary': const {},
          'items': schedules
              .map((item) => Map<String, dynamic>.from(item))
              .toList(),
          'packages': packages
              .map((item) => {'id': item['id'], 'name': item['name']})
              .toList(),
        };
      case 'Jamaah':
        return {
          'summary': const {},
          'items': jamaah.map((item) => Map<String, dynamic>.from(item)).toList(),
          'packages': packages
              .map((item) => {'id': item['id'], 'name': item['name']})
              .toList(),
        };
      case 'Travel':
        return {
          'summary': const {},
          'items': travels
              .map((item) => Map<String, dynamic>.from(item))
              .toList(),
        };
      default:
        return {'summary': const {}, 'items': const []};
    }
  }

  @override
  Future<String> createPackage({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    lastPackagePayload = sanitizePackagePayload(payload, isCreate: true);
    final id = 'pkg-${_packageId++}';
    packages.add({
      ...lastPackagePayload!,
      'id': id,
      'moderation_status': 'draft',
    });
    return id;
  }

  @override
  Future<void> updatePackage({
    required String profileId,
    required String packageId,
    required Map<String, dynamic> payload,
  }) async {
    lastPackagePayload = sanitizePackagePayload(payload);
  }

  @override
  Future<void> deletePackage({
    required String profileId,
    required String packageId,
  }) async {
    deletedPackageId = packageId;
    packages.removeWhere((item) => item['id'] == packageId);
  }

  @override
  Future<void> createSchedule({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    lastSchedulePayload = sanitizeSchedulePayload(
      payload,
      allowedPackageIds: packages.map((item) => item['id'] as String).toList(),
    );
  }

  @override
  Future<void> updateSchedule({
    required String profileId,
    required String scheduleId,
    required Map<String, dynamic> payload,
  }) async {
    lastSchedulePayload = sanitizeSchedulePayload(
      payload,
      allowedPackageIds: packages.map((item) => item['id'] as String).toList(),
    );
  }

  @override
  Future<void> deleteSchedule({
    required String profileId,
    required String scheduleId,
  }) async {
    deletedScheduleId = scheduleId;
    schedules.removeWhere((item) => item['id'] == scheduleId);
  }

  @override
  Future<void> updateJamaahByTravel({
    required String profileId,
    required String jamaahId,
    required Map<String, dynamic> payload,
  }) async {
    lastJamaahId = jamaahId;
    lastJamaahPayload = sanitizeJamaahManagementPayload(payload);
  }

  @override
  Future<void> deleteJamaahByTravel({
    required String profileId,
    required String jamaahId,
  }) async {
    deletedJamaahId = jamaahId;
    jamaah.removeWhere((item) => item['id'] == jamaahId);
  }

  @override
  Future<void> updatePackagePublication({
    required String packageId,
    required bool isPublished,
  }) async {
    publicationCalls.add({
      'packageId': packageId,
      'isPublished': isPublished,
    });
    for (final item in packages) {
      if (item['id'] == packageId) {
        item['is_published'] = isPublished;
      }
    }
  }

  @override
  Future<void> suspendTravel({
    required String travelId,
    required String reason,
  }) async {
    suspendCalls.add({'travelId': travelId, 'reason': reason});
    for (final item in travels) {
      if (item['id'] == travelId) {
        item['verification_status'] = 'suspended';
        item['rejection_reason'] = reason;
      }
    }
  }
}
