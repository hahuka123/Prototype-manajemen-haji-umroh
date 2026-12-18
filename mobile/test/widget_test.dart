import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/main.dart';
import 'package:mobile/auth/auth_controller.dart';
import 'package:mobile/data/repositories/safar_repository.dart';
import 'package:mobile/pages/role_shell.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
      expect(find.text('Paket perjalanan'), findsOneWidget);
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
