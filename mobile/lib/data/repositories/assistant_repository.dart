import 'package:supabase_flutter/supabase_flutter.dart';

const assistantMaxMessageLength = 1000;
const assistantSupportedRoles = {'jamaah', 'travel', 'platform_admin'};
const assistantDisclaimer =
    'SAFAR AI bersifat read-only. Jawaban bukan tindakan administratif dan tidak '
    'mengubah data, pembayaran, dokumen, atau status verifikasi.';

class AssistantException implements Exception {
  const AssistantException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AssistantReply {
  const AssistantReply({
    required this.reply,
    required this.mode,
    this.model,
    this.disclaimer = assistantDisclaimer,
  });

  final String reply;
  final String mode;
  final String? model;
  final String disclaimer;
}

class AssistantRepository {
  AssistantRepository(this._client);

  final SupabaseClient _client;

  Future<AssistantReply> ask(String rawMessage) async {
    final message = rawMessage.trim();
    if (message.isEmpty) {
      throw const AssistantException('Pertanyaan wajib diisi.');
    }
    if (message.length > assistantMaxMessageLength) {
      throw const AssistantException(
        'Pertanyaan terlalu panjang. Maksimal 1000 karakter.',
      );
    }

    try {
      final response = await _client.functions.invoke(
        'safar-assistant',
        body: {'message': message},
      );
      final data = response.data;
      if (data is! Map) {
        throw const AssistantException(
          'SAFAR AI mengembalikan jawaban yang tidak valid.',
        );
      }
      if (data['ok'] != true) {
        final error = data['error'];
        throw AssistantException(
          error is String && error.trim().isNotEmpty
              ? error.trim()
              : 'SAFAR AI belum dapat menjawab pertanyaan Anda.',
        );
      }
      final reply = data['reply'];
      if (reply is! String || reply.trim().isEmpty) {
        throw const AssistantException(
          'SAFAR AI tidak mengembalikan jawaban.',
        );
      }
      return AssistantReply(
        reply: reply.trim(),
        mode: data['mode'] == 'provider' ? 'provider' : 'rules',
        model: data['model'] is String ? data['model'] as String : null,
        disclaimer: data['disclaimer'] is String &&
                (data['disclaimer'] as String).trim().isNotEmpty
            ? (data['disclaimer'] as String).trim()
            : assistantDisclaimer,
      );
    } on AssistantException {
      rethrow;
    } on FunctionException catch (error) {
      throw AssistantException(_extractErrorMessage(error));
    } catch (_) {
      throw const AssistantException(
        'SAFAR AI belum dapat dihubungi. Periksa koneksi Anda lalu coba lagi.',
      );
    }
  }

  String _extractErrorMessage(FunctionException error) {
    final details = error.details;
    if (details is Map && details['error'] is String) {
      final message = (details['error'] as String).trim();
      if (message.isNotEmpty) return message;
    }
    if (details is String && details.trim().isNotEmpty) {
      return details.trim();
    }
    if (error.status == 401 || error.status == 403) {
      return 'Sesi login tidak valid atau SAFAR AI tidak tersedia untuk role ini.';
    }
    if (error.status == 429) {
      return 'Terlalu banyak pertanyaan. Silakan tunggu sebentar lalu coba lagi.';
    }
    return 'SAFAR AI belum dapat dihubungi. Periksa koneksi Anda lalu coba lagi.';
  }
}
