import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_controller.dart';
import '../core/theme/app_theme.dart';
import '../data/repositories/safar_repository.dart';
import '../pages/login_page.dart';
import '../pages/role_shell.dart';

class SafarHome extends StatelessWidget {
  const SafarHome({required this.authController, super.key});

  final AuthController authController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: authController,
      builder: (context, _) {
        if (authController.loading && authController.user == null) {
          return const _LoadingPage();
        }
        if (authController.profile case final profile?) {
          return RoleShell(
            authController: authController,
            repository: SafarRepository(Supabase.instance.client),
            profile: profile,
          );
        }
        if (authController.user != null) {
          return _ProfileProblemPage(authController: authController);
        }
        return LoginPage(authController: authController);
      },
    );
  }
}

class _LoadingPage extends StatelessWidget {
  const _LoadingPage();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(child: CircularProgressIndicator(color: AppTheme.green)),
  );
}

class _ProfileProblemPage extends StatelessWidget {
  const _ProfileProblemPage({required this.authController});

  final AuthController authController;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.shield_outlined,
                size: 44,
                color: AppTheme.green,
              ),
              const SizedBox(height: 16),
              const Text(
                'Profil belum dapat diverifikasi',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                authController.error ??
                    'Akses dihentikan sampai profil SAFAR valid.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                children: [
                  OutlinedButton(
                    onPressed: authController.retryProfile,
                    child: const Text('Coba lagi'),
                  ),
                  FilledButton(
                    onPressed: authController.signOut,
                    child: const Text('Keluar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
