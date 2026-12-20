import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/main.dart';
import 'package:mobile/auth/auth_controller.dart';
import 'package:mobile/data/repositories/safar_repository.dart';
import 'package:mobile/pages/role_shell.dart';
import 'package:mobile/pages/section_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _jamaahProfile = <String, dynamic>{
  'id': 'test-profile',
  'full_name': 'Jamaah Uji Lokal',
  'role': 'jamaah',
  'phone': '081234567890',
};

const _jamaahRow = <String, dynamic>{
  'id': 'jamaah-1',
  'profile_id': 'test-profile',
  'nik': '3201123456780001',
  'passport_number': 'A1234567',
  'birth_date': '1990-05-15',
  'gender': 'Laki-laki',
  'phone': '081234567890',
  'address': 'Jl. Merpati No. 12',
  'status': 'Pendaftaran',
  'package_id': null,
  'packages': null,
};

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<AuthController> _pumpRoleShell(
  WidgetTester tester,
  SafarRepository repository, {
  required Map<String, dynamic> profile,
}) async {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-publishable-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  final authController = AuthController(client);
  addTearDown(authController.dispose);

  await tester.pumpWidget(
    MaterialApp(
      home: RoleShell(
        authController: authController,
        repository: repository,
        profile: profile,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return authController;
}

void main() {
  testWidgets('menampilkan bantuan konfigurasi saat Supabase belum disetel', (
    tester,
  ) async {
    await tester.pumpWidget(const SafarApp());

    expect(find.text('Konfigurasi Supabase diperlukan'), findsOneWidget);
    expect(find.textContaining('service role key'), findsOneWidget);
  });

  testWidgets(
    'navigasi Jamaah menampilkan Paket dan tidak membuka halaman Travel',
    (tester) async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-publishable-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final authController = AuthController(client);
      addTearDown(authController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: RoleShell(
            authController: authController,
            repository: _MemoryRepository(client),
            profile: const {
              'id': 'test-profile',
              'full_name': 'Jamaah Uji Lokal',
              'role': 'jamaah',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Assalamu’alaikum'), findsOneWidget);
      expect(find.byIcon(Icons.flight_outlined), findsOneWidget);
      expect(find.byIcon(Icons.apartment_outlined), findsNothing);

      await tester.tap(find.byIcon(Icons.flight_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Paket Perjalanan'), findsOneWidget);
      expect(find.text('Daftar Travel'), findsNothing);
    },
  );

  testWidgets(
    'tab Paket Jamaah menampilkan katalog publik Travel terverifikasi',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-publishable-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final authController = AuthController(client);
      addTearDown(authController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: RoleShell(
            authController: authController,
            repository: _CatalogRepository(client),
            profile: const {
              'id': 'test-profile',
              'full_name': 'Jamaah Uji Lokal',
              'role': 'jamaah',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.flight_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Jelajahi paket'), findsOneWidget);
      expect(find.text('Umroh 9 Hari'), findsOneWidget);
      expect(find.text('Travel Uji Terverifikasi'), findsOneWidget);
      expect(find.text('Rp 27.500.000'), findsOneWidget);
      expect(find.text('Sisa 12 kursi'), findsOneWidget);
      expect(find.text('Ajukan pendaftaran'), findsOneWidget);
    },
  );

  testWidgets('Jamaah mengajukan booking paket langsung dari mobile', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repository = _JamaahFlowRepository(client);

    await _pumpRoleShell(tester, repository, profile: _jamaahProfile);

    await tester.tap(find.byIcon(Icons.flight_outlined));
    await tester.pumpAndSettle();

    final bookButton = find.text('Ajukan pendaftaran');
    await tester.scrollUntilVisible(
      bookButton,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(bookButton);
    await tester.pumpAndSettle();

    expect(find.text('Ajukan booking paket'), findsOneWidget);
    expect(find.text('Jamaah utama'), findsOneWidget);

    final fields = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .toList();
    expect(fields[0].controller?.text, 'Jamaah Uji Lokal');
    expect(fields[1].controller?.text, '3201123456780001');
    expect(fields[2].controller?.text, 'A1234567');
    expect(fields[3].controller?.text, '1990-05-15');
    expect(fields[4].controller?.text, '081234567890');
    expect(fields[5].controller?.text, 'Jl. Merpati No. 12');

    await tester.enterText(
      find.byType(TextField).last,
      'Mohon kamar berdekatan',
    );
    await tester.tap(find.text('Kirim booking'));
    await tester.pumpAndSettle();

    expect(repository.createCalls, 1);
    expect(repository.lastPackageId, 'pkg-1');
    expect(repository.lastNotes, 'Mohon kamar berdekatan');
    expect(repository.lastTravelers, hasLength(1));
    final traveler = repository.lastTravelers!.single;
    expect(traveler['full_name'], 'Jamaah Uji Lokal');
    expect(traveler['nik'], '3201123456780001');
    expect(traveler['birth_date'], '1990-05-15');
    expect(traveler['gender'], 'Laki-laki');
    expect(traveler['is_primary'], isTrue);
    expect(traveler.containsKey('role'), isFalse);
    expect(traveler.containsKey('status'), isFalse);

    expect(repository.paketLoads, greaterThanOrEqualTo(2));
    expect(find.text('Ajukan booking paket'), findsNothing);
    expect(
      find.text(
        'Booking request terkirim (SAFAR-ORD-001). Menunggu respons Travel.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('tombol pendaftaran nonaktif saat kuota paket penuh', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repository = _JamaahFlowRepository(client, seatsLeft: 0);

    await _pumpRoleShell(tester, repository, profile: _jamaahProfile);
    await tester.tap(find.byIcon(Icons.flight_outlined));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Kuota penuh'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Kuota penuh'), findsOneWidget);
    expect(find.text('Ajukan pendaftaran'), findsNothing);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Kuota penuh'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('Jamaah mengedit profil dari mobile dan NIK tetap permanen', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repository = _JamaahFlowRepository(client);

    await _pumpRoleShell(tester, repository, profile: _jamaahProfile);
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();

    expect(find.text('Profil Saya'), findsOneWidget);
    expect(find.text('Edit Profil'), findsOneWidget);
    expect(find.textContaining('NIK: 3201123456780001'), findsOneWidget);

    await tester.ensureVisible(find.text('Edit Profil'));
    await tester.tap(find.text('Edit Profil'));
    await tester.pumpAndSettle();

    expect(find.text('Edit profil'), findsOneWidget);
    expect(find.text('NIK (permanen)'), findsOneWidget);
    final fields = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .toList();
    expect(fields[0].controller?.text, 'Jamaah Uji Lokal');
    expect(fields[1].controller?.text, '081234567890');
    expect(fields[2].controller, isNull);
    expect(find.text('3201123456780001'), findsOneWidget);
    expect(fields[3].controller?.text, 'A1234567');
    expect(fields[4].controller?.text, '1990-05-15');
    expect(fields[5].controller?.text, 'Jl. Merpati No. 12');

    await tester.enterText(find.byType(TextFormField).at(0), '');
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();
    expect(find.text('Nama lengkap wajib diisi.'), findsOneWidget);
    expect(repository.updateCalls, 0);

    await tester.enterText(find.byType(TextFormField).at(0), 'Ahmad Fauzi');
    await tester.enterText(find.byType(TextFormField).at(1), '081299998888');
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();

    expect(repository.updateCalls, 1);
    expect(repository.lastProfileUpdate?['fullName'], 'Ahmad Fauzi');
    expect(repository.lastProfileUpdate?['phone'], '081299998888');
    expect(repository.lastProfileUpdate?['passportNumber'], 'A1234567');
    expect(repository.lastProfileUpdate?['gender'], 'Laki-laki');
    expect(repository.lastProfileUpdate?['birthDate'], '1990-05-15');
    expect(repository.lastProfileUpdate?['address'], 'Jl. Merpati No. 12');
    expect(repository.lastProfileUpdate?['includeJamaahData'], isTrue);
    expect(repository.lastProfileUpdate?.containsKey('nik'), isFalse);
    expect(repository.profileLoads, greaterThanOrEqualTo(2));
    expect(find.text('Edit profil'), findsNothing);
    expect(
      find.text('Profil data jamaah berhasil diperbarui.'),
      findsOneWidget,
    );
  });

  testWidgets('Jamaah tanpa data jamaah hanya memperbarui profil akun', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repository = _JamaahFlowRepository(client, jamaah: null);

    await _pumpRoleShell(tester, repository, profile: _jamaahProfile);
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit Profil'));
    await tester.pumpAndSettle();

    expect(find.text('NIK (permanen)'), findsNothing);
    expect(find.textContaining('booking paket pertama'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));

    await tester.enterText(find.byType(TextFormField).at(0), 'Akun Baru');
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();

    expect(repository.updateCalls, 1);
    expect(repository.lastProfileUpdate?['fullName'], 'Akun Baru');
    expect(repository.lastProfileUpdate?['includeJamaahData'], isFalse);
    expect(
      find.textContaining('Profil akun berhasil diperbarui.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'role Travel dan Platform Admin tidak melihat aksi khusus jamaah',
    (tester) async {
      _usePhoneViewport(tester);
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-publishable-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );

      for (final role in ['travel', 'platform_admin']) {
        final repository = _JamaahFlowRepository(
          client,
          summaryRole: role,
          summaryName: role == 'travel' ? 'Travel Uji' : 'Admin Uji',
          includeJamaahRowForRole: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SectionPage(
                key: ValueKey('$role-profil'),
                role: role,
                profile: {
                  'id': 'test-profile',
                  'full_name': role == 'travel' ? 'Travel Uji' : 'Admin Uji',
                  'role': role,
                  'phone': '081234567890',
                },
                section: 'Profil',
                repository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Edit Profil'), findsNothing);
        expect(find.textContaining('portal web SAFAR'), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SectionPage(
                key: ValueKey('$role-paket'),
                role: role,
                profile: {
                  'id': 'test-profile',
                  'full_name': role == 'travel' ? 'Travel Uji' : 'Admin Uji',
                  'role': role,
                },
                section: 'Paket',
                repository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Umroh 9 Hari'), findsOneWidget);
        expect(find.text('Ajukan pendaftaran'), findsNothing);
        expect(find.text('Kuota penuh'), findsNothing);
      }
    },
  );
}

class _CatalogRepository extends SafarRepository {
  _CatalogRepository(super.client);

  @override
  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async => switch (section) {
    'Paket' => {
      'summary': const {},
      'items': [
        {
          'id': 'pkg-1',
          'travel_name': 'Travel Uji Terverifikasi',
          'name': 'Umroh 9 Hari',
          'type': 'Umroh',
          'category': 'umrah',
          'price': 27500000,
          'departure_date': '2027-01-10',
          'return_date': '2027-01-19',
          'duration': 9,
          'seats_left': 12,
          'average_rating': 4.8,
          'is_published': true,
        },
      ],
      'own_package': const {},
      'notice': null,
    },
    _ => {'summary': const {}, 'items': const []},
  };
}

class _MemoryRepository extends SafarRepository {
  _MemoryRepository(super.client);

  @override
  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async => {'summary': const {}, 'items': const []};
}

class _JamaahFlowRepository extends SafarRepository {
  _JamaahFlowRepository(
    super.client, {
    this.seatsLeft = 12,
    Map<String, dynamic>? jamaah = _jamaahRow,
    this.summaryRole = 'jamaah',
    this.summaryName = 'Jamaah Uji Lokal',
    this.includeJamaahRowForRole = true,
  }) : jamaahRow = jamaah;

  final int seatsLeft;
  final Map<String, dynamic>? jamaahRow;
  final String summaryRole;
  final String summaryName;
  final bool includeJamaahRowForRole;

  int paketLoads = 0;
  int profileLoads = 0;
  int createCalls = 0;
  int updateCalls = 0;
  String? lastPackageId;
  List<Map<String, dynamic>>? lastTravelers;
  String? lastNotes;
  Map<String, dynamic>? lastProfileUpdate;
  List<Map<String, dynamic>> orders = [];

  @override
  Future<Map<String, dynamic>?> jamaahForProfile(String profileId) async {
    if (jamaahRow == null) return null;
    return {...jamaahRow!, 'profile_id': profileId};
  }

  @override
  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async {
    if (section == 'Paket') {
      paketLoads++;
      return {
        'summary': const {},
        'items': [
          {
            'id': 'pkg-1',
            'travel_name': 'Travel Uji Terverifikasi',
            'name': 'Umroh 9 Hari',
            'type': 'Umroh',
            'category': 'umrah',
            'price': 27500000,
            'departure_date': '2027-01-10',
            'return_date': '2027-01-19',
            'duration': 9,
            'seats_left': seatsLeft,
            'average_rating': 4.8,
            'is_published': true,
          },
        ],
        'own_package': const {},
        'orders': orders,
        'notice': null,
      };
    }
    if (section == 'Profil') {
      profileLoads++;
      return {
        'summary': {
          'id': profileId,
          'full_name': summaryName,
          'role': summaryRole,
          'phone': '081234567890',
        },
        'items': role == 'jamaah' && jamaahRow != null
            ? [
                {
                  ...jamaahRow!,
                  'packages': {
                    'name': 'Umroh 9 Hari',
                    'departure_date': '2027-01-10',
                  },
                },
              ]
            : const [],
      };
    }
    return {'summary': const {}, 'items': const []};
  }

  @override
  Future<Map<String, dynamic>> createBookingRequest({
    required String packageId,
    required List<Map<String, dynamic>> travelers,
    String? customerNotes,
  }) async {
    createCalls++;
    lastPackageId = packageId;
    lastTravelers = travelers;
    lastNotes = customerNotes;
    orders = [
      {
        'id': 'order-1',
        'order_number': 'SAFAR-ORD-001',
        'status': 'requested',
        'traveler_count': travelers.length,
        'total_amount': 27500000 * travelers.length,
        'rejection_reason': null,
        'packages': {'name': 'Umroh 9 Hari', 'departure_date': '2027-01-10'},
        'travels': {'name': 'Travel Uji Terverifikasi'},
      },
    ];
    return {
      'order_id': 'order-1',
      'order_number': 'SAFAR-ORD-001',
      'status': 'requested',
      'traveler_count': travelers.length,
      'unit_price': 27500000,
      'total_amount': 27500000 * travelers.length,
      'travel_id': 'travel-1',
      'package_id': packageId,
    };
  }

  @override
  Future<String> updateMyProfile({
    required String fullName,
    required String phone,
    String? address,
    String? passportNumber,
    String? gender,
    String? birthDate,
    bool includeJamaahData = false,
  }) async {
    updateCalls++;
    lastProfileUpdate = {
      'fullName': fullName,
      'phone': phone,
      'address': address,
      'passportNumber': passportNumber,
      'gender': gender,
      'birthDate': birthDate,
      'includeJamaahData': includeJamaahData,
    };
    return includeJamaahData
        ? 'Profil data jamaah berhasil diperbarui.'
        : 'Profil akun berhasil diperbarui. Data NIK, paspor, dan alamat '
              'akan dilengkapi saat Anda memesan paket.';
  }
}
