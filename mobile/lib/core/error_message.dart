import 'package:supabase_flutter/supabase_flutter.dart';

/// Mengubah error Supabase/validasi menjadi pesan yang ramah dibaca pengguna.
String friendlyError(Object error) {
  if (error is ArgumentError) return '${error.message}';
  if (error is StateError) return error.message;
  if (error is PostgrestException) return error.message;
  if (error is AuthException) return error.message;
  return '$error'.replaceFirst(RegExp(r'^(Exception|Bad state):\s*'), '');
}
