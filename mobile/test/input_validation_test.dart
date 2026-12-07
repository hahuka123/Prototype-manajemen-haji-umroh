import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/validation/input_validation.dart';

void main() {
  group('validasi SAFAR', () {
    test('menolak email kosong dan format yang tidak valid', () {
      expect(InputValidation.email(''), isNotNull);
      expect(InputValidation.email('email-tidak-valid'), isNotNull);
      expect(InputValidation.email('jamaah@example.com'), isNull);
    });

    test('memastikan nominal cicilan positif dan tidak melebihi tagihan', () {
      expect(InputValidation.transferAmount('0', 100), isNotNull);
      expect(InputValidation.transferAmount('101', 100), isNotNull);
      expect(InputValidation.transferAmount('100', 100), isNull);
    });

    test('kelengkapan menghitung hanya dokumen Lengkap, unik dan dikenal', () {
      final docs = [
        {'document_type': 'ktp', 'status': 'Lengkap'},
        {'document_type': 'ktp', 'status': 'Lengkap'},
        {'document_type': 'kk', 'status': 'Menunggu Verifikasi'},
        {'document_type': 'passport', 'status': 'Lengkap'},
        {'document_type': 'unknown', 'status': 'Lengkap'},
      ];

      expect(InputValidation.verifiedDocumentPercentage(docs), 33);
    });
  });
}
