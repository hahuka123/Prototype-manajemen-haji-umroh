class SupabaseConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Custom scheme yang harus terdaftar di Supabase Auth Redirect URLs
  /// dan di intent-filter AndroidManifest.
  static const oauthRedirectUrl = 'safar://login-callback';

  static bool get isConfigured =>
      url.startsWith('https://') &&
      url.contains('.supabase.co') &&
      anonKey.isNotEmpty &&
      !anonKey.contains('your-anon-key');
}
