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
