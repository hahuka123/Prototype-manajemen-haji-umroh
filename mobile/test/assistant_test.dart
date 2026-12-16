import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/auth/auth_controller.dart';
import 'package:mobile/data/repositories/assistant_repository.dart';
import 'package:mobile/data/repositories/safar_repository.dart';
import 'package:mobile/pages/role_shell.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('repository menolak pertanyaan kosong dan terlalu panjang', () async {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repository = AssistantRepository(client);

    await expectLater(
      repository.ask('   '),
      throwsA(
        isA<AssistantException>().having(
          (error) => error.message,
          'message',
          contains('wajib diisi'),
        ),
      ),
    );
    await expectLater(
      repository.ask('a' * (assistantMaxMessageLength + 1)),
      throwsA(
        isA<AssistantException>().having(
          (error) => error.message,
          'message',
          contains('terlalu panjang'),
        ),
      ),
    );
  });

  testWidgets('role Jamaah dapat membuka SAFAR AI dan menerima jawaban', (
    tester,
  ) async {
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
          repository: _FakeAssistantRepository(client),
          profile: const {
            'id': 'test-profile',
            'full_name': 'Jamaah Uji Lokal',
            'role': 'jamaah',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.auto_awesome_outlined));
    await tester.pumpAndSettle();

    expect(find.text('SAFAR AI'), findsWidgets);
    expect(find.textContaining('Saya hanya membaca ringkasan'), findsOneWidget);

    await tester.tap(find.text('Bagaimana status pesanan saya?'));
    await tester.pumpAndSettle();

    expect(find.text('Jawaban uji read-only'), findsOneWidget);
  });

  testWidgets('percakapan SAFAR AI bertahan saat berpindah tab', (tester) async {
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
          repository: _FakeAssistantRepository(client),
          profile: const {
            'id': 'test-profile',
            'full_name': 'Jamaah Uji Lokal',
            'role': 'jamaah',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.auto_awesome_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bagaimana status pesanan saya?'));
    await tester.pumpAndSettle();
    expect(find.text('Jawaban uji read-only'), findsOneWidget);

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.auto_awesome_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Jawaban uji read-only'), findsOneWidget);
  });
}

class _FakeAssistantRepository extends SafarRepository {
  _FakeAssistantRepository(super.client);

  @override
  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async => {'summary': const {}, 'items': const []};

  @override
  Future<AssistantReply> askAssistant(String message) async {
    return const AssistantReply(
      reply: 'Jawaban uji read-only',
      mode: 'rules',
    );
  }
}
