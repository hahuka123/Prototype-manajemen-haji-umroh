import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/auth_controller.dart';
import 'core/config/supabase_config.dart';
import 'core/theme/app_theme.dart';
import 'navigation/safar_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
    );
  }

  runApp(const SafarApp());
}

class SafarApp extends StatefulWidget {
  const SafarApp({super.key});

  @override
  State<SafarApp> createState() => _SafarAppState();
}

class _SafarAppState extends State<SafarApp> {
  AuthController? _authController;

  @override
  void initState() {
    super.initState();
    if (SupabaseConfig.isConfigured) {
      _authController = AuthController(Supabase.instance.client);
    }
  }

  @override
  void dispose() {
    _authController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SAFAR',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: _authController == null
          ? const _ConfigurationRequiredPage()
          : SafarHome(authController: _authController!),
    );
  }
}

class _ConfigurationRequiredPage extends StatelessWidget {
  const _ConfigurationRequiredPage();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.settings_rounded, size: 48, color: Color(0xff087f5b)),
              SizedBox(height: 16),
              Text(
                'Konfigurasi Supabase diperlukan',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 12),
              Text(
                'Jalankan aplikasi dengan SUPABASE_URL dan SUPABASE_ANON_KEY '
                'dari proyek SAFAR yang sama. Jangan gunakan service role key.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
