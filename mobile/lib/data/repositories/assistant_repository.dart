import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

const assistantMaxMessageLength = 1000;
const assistantTimeout = Duration(seconds: 30);
const assistantRetryDelay = Duration(milliseconds: 700);
const assistantSupportedRoles = {'jamaah', 'travel', 'platform_admin'};
const assistantDisclaimer =
    'SAFAR AI bersifat read-only. Jawaban bukan tindakan administratif dan tidak '
    'mengubah data, pembayaran, dokumen, atau status verifikasi.';
const _unavailableMessage =
    'SAFAR AI belum dapat dihubungi. Periksa koneksi Anda lalu coba lagi.';

class AssistantException implements Exception {
  const AssistantException(this.message, {this.retryable = false});

  final String message;
  final bool retryable;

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

    AssistantException? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await _request(message);
      } on TimeoutException {
        lastError = const AssistantException(
          'SAFAR AI membutuhkan waktu terlalu lama untuk menjawab. '
          'Coba lagi sebentar lagi.',
          retryable: true,
        );
      } on AssistantException catch (error) {
        lastError = error;
        if (!error.retryable || attempt == 1) rethrow;
        await Future<void>.delayed(assistantRetryDelay);
        continue;
      } catch (_) {
        lastError = const AssistantException(
          _unavailableMessage,
          retryable: true,
        );
      }

      if (attempt == 1) {
        throw lastError;
      }
      await Future<void>.delayed(assistantRetryDelay);
    }

    throw lastError ?? const AssistantException(_unavailableMessage);
  }

  Future<AssistantReply> _request(String message) async {
    try {
      final response = await _client.functions
          .invoke('safar-assistant', body: {'message': message})
          .timeout(assistantTimeout);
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
    } on TimeoutException {
      rethrow;
    } on FunctionException catch (error) {
      throw _mapFunctionException(error);
    } catch (_) {
      throw const AssistantException(_unavailableMessage, retryable: true);
    }
  }

  AssistantException _mapFunctionException(FunctionException error) {
    final details = error.details;
    if (details is Map && details['error'] is String) {
      final message = (details['error'] as String).trim();
      if (message.isNotEmpty) {
        return AssistantException(message, retryable: _isRetryableStatus(error.status));
      }
    }
    if (details is String && details.trim().isNotEmpty) {
      return AssistantException(
        details.trim(),
        retryable: _isRetryableStatus(error.status),
      );
    }

    final status = error.status;
    if (status == 401) {
      return const AssistantException(
        'Sesi login Anda sudah berakhir. Silakan login ulang lalu buka SAFAR AI kembali.',
      );
    }
    if (status == 403) {
      return const AssistantException(
        'SAFAR AI belum tersedia untuk akun ini.',
      );
    }
    if (status == 429) {
      return const AssistantException(
        'Terlalu banyak pertanyaan. Tunggu sebentar lalu coba lagi.',
        retryable: true,
      );
    }
    if (status >= 500) {
      return AssistantException(
        'Server SAFAR AI sedang sibuk (HTTP $status). Silakan coba lagi.',
        retryable: true,
      );
    }
    return const AssistantException(_unavailableMessage);
  }

  bool _isRetryableStatus(int status) {
    return status == 429 || status >= 500;
  }
}
