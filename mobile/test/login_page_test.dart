import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/auth/auth_controller.dart';
import 'package:mobile/pages/login_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets(
    'halaman login menampilkan tombol Google dan toggle lihat kata sandi',
    (tester) async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-publishable-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final authController = AuthController(client);
      addTearDown(authController.dispose);

      await tester.pumpWidget(
        MaterialApp(home: LoginPage(authController: authController)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Masuk dengan Google'), findsOneWidget);

      final passwordField = find.byType(TextFormField).at(1);
      final passwordEditable = find.descendant(
        of: passwordField,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(passwordEditable).obscureText, isTrue);

      await tester.tap(find.byTooltip('Tampilkan kata sandi'));
      await tester.pump();
      expect(tester.widget<EditableText>(passwordEditable).obscureText, isFalse);

      await tester.tap(find.byTooltip('Sembunyikan kata sandi'));
      await tester.pump();
      expect(tester.widget<EditableText>(passwordEditable).obscureText, isTrue);
    },
  );
}
