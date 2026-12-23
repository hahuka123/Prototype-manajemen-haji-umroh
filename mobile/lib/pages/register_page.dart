import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../core/theme/app_theme.dart';
import '../core/validation/input_validation.dart';

/// Halaman pendaftaran akun publik SAFAR, mengikuti `/register` pada web.
///
/// Pendaftaran selalu membuat akun role `jamaah` lewat metadata Supabase Auth;
/// role final ditetapkan otoritatif oleh trigger database.
class RegisterPage extends StatefulWidget {
  const RegisterPage({required this.authController, super.key});

  final AuthController authController;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;
  bool _obscurePassword = true;
  bool _success = false;
  String? _error;

  @override
  void dispose() {
    _fullName.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.authController.register(
        email: _email.text,
        password: _password.text,
        fullName: _fullName.text,
        phone: _phone.text,
      );
      if (mounted) setState(() => _success = true);
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString().replaceFirst('AuthException: ', '');
    final lower = message.toLowerCase();
    if (lower.contains('already registered') ||
        lower.contains('already been registered')) {
      return 'Email sudah terdaftar. Silakan masuk menggunakan akun Anda.';
    }
    if (lower.contains('password should be at least') ||
        lower.contains('password is too short')) {
      return 'Kata sandi terlalu pendek. Gunakan minimal 6 karakter.';
    }
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('clientexception') ||
        lower.contains('connection') ||
        lower.contains('timeout')) {
      return 'Tidak dapat terhubung ke server SAFAR. Periksa koneksi '
          'internet Anda lalu coba lagi.';
    }
    return message;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Daftar Akun'),
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _submitting ? null : () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: _success ? _buildSuccess() : _buildForm(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSuccess() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            color: AppTheme.green.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(
            Icons.check_circle_outline_rounded,
            color: AppTheme.green,
            size: 34,
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Pendaftaran berhasil!',
          style: TextStyle(
            color: AppTheme.ink,
            fontSize: 25,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Akun jamaah Anda sudah dibuat. Silakan masuk menggunakan email '
          'dan kata sandi yang baru didaftarkan.',
          style: TextStyle(color: Color(0xff61736a), height: 1.5),
        ),
        const SizedBox(height: 24),
        FilledButton(
          key: const Key('register-success-login-button'),
          onPressed: () => Navigator.of(context).maybePop(),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
          child: const Text('Masuk sekarang'),
        ),
      ],
    );
  }

  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            color: AppTheme.green.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(
            Icons.person_add_alt_1_rounded,
            color: AppTheme.green,
            size: 34,
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Daftar Akun Baru',
          style: TextStyle(
            color: AppTheme.ink,
            fontSize: 27,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Buat akun jamaah untuk merencanakan ibadah haji dan umroh melalui '
          'Travel terverifikasi di SAFAR.',
          style: TextStyle(color: Color(0xff61736a), height: 1.5),
        ),
        if (_error case final errorMessage?) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xfffff1f0),
              border: Border.all(color: const Color(0xfffecdca)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline,
                  color: Color(0xffb42318),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    errorMessage,
                    style: const TextStyle(
                      color: Color(0xffb42318),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('register-full-name'),
                controller: _fullName,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  labelText: 'Nama lengkap (sesuai KTP)',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (value) => InputValidation.fullName(value ?? ''),
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('register-phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumber],
                decoration: const InputDecoration(
                  labelText: 'No. WhatsApp',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (value) => InputValidation.phoneNumber(value ?? ''),
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('register-email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Alamat email',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
                validator: (value) => InputValidation.email(value ?? ''),
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('register-password'),
                controller: _password,
                obscureText: _obscurePassword,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: 'Kata sandi',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Tampilkan kata sandi'
                        : 'Sembunyikan kata sandi',
                    onPressed: () {
                      setState(() => _obscurePassword = !_obscurePassword);
                    },
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) => InputValidation.password(value ?? ''),
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 22),
              FilledButton(
                key: const Key('register-submit-button'),
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: _submitting
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Daftar Akun'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Sudah punya akun?',
              style: TextStyle(color: Color(0xff77877f), fontSize: 13),
            ),
            TextButton(
              key: const Key('register-back-to-login'),
              onPressed: _submitting
                  ? null
                  : () => Navigator.of(context).maybePop(),
              child: const Text('Masuk di sini'),
            ),
          ],
        ),
      ],
    );
  }
}
