import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/supabase_config.dart';
import '../core/validation/input_validation.dart';

const validSafarRoles = {'platform_admin', 'travel', 'jamaah'};
const webOnlySafarRoles = {'kemenhaj_verifier'};

class AuthController extends ChangeNotifier {
  AuthController(this._client) {
    _subscription = _client.auth.onAuthStateChange.listen(_onAuthStateChange);
    _restoreSession();
  }

  final SupabaseClient _client;
  late final StreamSubscription<AuthState> _subscription;
  Map<String, dynamic>? profile;
  bool loading = true;
  String? error;
  int _loadVersion = 0;
  String? _profileLoadUserId;
  Future<void>? _profileLoadFuture;

  String? get role => profile?['role'] as String?;
  User? get user => _client.auth.currentUser;

  Future<void> _restoreSession() async {
    final session = _client.auth.currentSession;
    if (session == null) {
      loading = false;
      notifyListeners();
      return;
    }
    await _loadTrustedProfile(session.user.id, signOutWhenInvalid: true);
  }

  Future<void> _onAuthStateChange(AuthState state) async {
    if (state.event == AuthChangeEvent.signedOut || state.session == null) {
      profile = null;
      error = null;
      loading = false;
      notifyListeners();
      return;
    }
    if (state.event == AuthChangeEvent.initialSession) return;
    await _loadTrustedProfile(state.session!.user.id);
  }

  Future<void> _loadTrustedProfile(
    String userId, {
    bool signOutWhenInvalid = false,
  }) {
    final pending = _profileLoadFuture;
    if (pending != null && _profileLoadUserId == userId) {
      return pending;
    }
    late final Future<void> tracked;
    tracked = _performLoadTrustedProfile(
      userId,
      signOutWhenInvalid: signOutWhenInvalid,
    ).whenComplete(() {
      if (identical(_profileLoadFuture, tracked)) {
        _profileLoadFuture = null;
        _profileLoadUserId = null;
      }
    });
    _profileLoadUserId = userId;
    _profileLoadFuture = tracked;
    return tracked;
  }

  Future<void> _performLoadTrustedProfile(
    String userId, {
    bool signOutWhenInvalid = false,
  }) async {
    final version = ++_loadVersion;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await _client
          .from('profiles')
          .select('id, full_name, role, phone, created_at')
          .eq('id', userId)
          .maybeSingle();

      final databaseRole = result?['role'] as String?;
      if (result == null || !validSafarRoles.contains(databaseRole)) {
        profile = null;
        if (result != null && webOnlySafarRoles.contains(databaseRole)) {
          error =
              'Portal Verifikator Kemenhaj/Kemenag hanya tersedia di aplikasi '
              'web SAFAR. Silakan masuk melalui browser.';
        } else {
          error = result == null
              ? 'Profil SAFAR untuk akun ini belum tersedia.'
              : 'Role profil tidak dikenali. Hubungi administrator SAFAR.';
        }
        if (signOutWhenInvalid) await _client.auth.signOut();
        return;
      }

      if (version == _loadVersion) {
        profile = Map<String, dynamic>.from(result);
        error = null;
      }
    } on PostgrestException catch (exception) {
      if (version == _loadVersion) {
        profile = null;
        error = 'Gagal memuat profil dari Supabase: ${exception.message}';
      }
    } catch (exception) {
      if (version == _loadVersion) {
        profile = null;
        error = 'Tidak dapat memverifikasi profil: $exception';
      }
    } finally {
      if (version == _loadVersion) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> signIn(String email, String password) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || password.isEmpty) {
      throw const AuthException('Email dan kata sandi wajib diisi.');
    }

    error = null;
    loading = true;
    notifyListeners();
    try {
      final response = await _client.auth.signInWithPassword(
        email: cleanEmail,
        password: password,
      );
      final userId = response.user?.id;
      if (userId == null) {
        throw const AuthException('Supabase tidak mengembalikan pengguna.');
      }
      await _loadTrustedProfile(userId, signOutWhenInvalid: true);
      if (profile == null) {
        throw AuthException(error ?? 'Profil SAFAR tidak valid.');
      }
    } catch (_) {
      loading = false;
      notifyListeners();
      rethrow;
    }
  }

  /// Pendaftaran akun publik baru. Sama dengan `register` pada web SAFAR:
  /// metadata `full_name`, `phone`, dan `role: 'jamaah'` dikirim ke Supabase
  /// Auth; trigger `handle_new_user` menetapkan role jamaah secara otoritatif.
  Future<void> register({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanName = fullName.trim();
    final cleanPhone = phone.trim();

    final emailError = InputValidation.email(cleanEmail);
    if (emailError != null) throw AuthException(emailError);
    final passwordError = InputValidation.password(password);
    if (passwordError != null) throw AuthException(passwordError);
    final nameError = InputValidation.fullName(cleanName);
    if (nameError != null) throw AuthException(nameError);
    final phoneError = InputValidation.phoneNumber(cleanPhone);
    if (phoneError != null) throw AuthException(phoneError);

    error = null;
    try {
      await _client.auth.signUp(
        email: cleanEmail,
        password: password,
        data: {
          'full_name': cleanName,
          'phone': cleanPhone,
          'role': 'jamaah',
        },
      );
    } on AuthException {
      rethrow;
    } catch (exception) {
      throw AuthException('Pendaftaran gagal: $exception');
    }
  }

  Future<void> signInWithGoogle() async {
    final launched = await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: SupabaseConfig.oauthRedirectUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
      queryParams: const {'prompt': 'select_account'},
    );
    if (!launched) {
      throw const AuthException('Tidak dapat membuka layar login Google.');
    }
  }

  Future<void> retryProfile() async {
    final currentUser = user;
    if (currentUser == null) return;
    await _loadTrustedProfile(currentUser.id);
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
    profile = null;
    error = null;
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
