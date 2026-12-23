import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/auth/auth_controller.dart';
import 'package:mobile/core/validation/installment_payload.dart';
import 'package:mobile/core/validation/input_validation.dart';
import 'package:mobile/data/repositories/safar_repository.dart';
import 'package:mobile/pages/login_page.dart';
import 'package:mobile/pages/register_page.dart';
import 'package:mobile/pages/section_page.dart';
import 'package:mobile/pages/transfer_payment_dialog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _travelId = '11111111-1111-4111-8111-111111111111';

SupabaseClient _testClient() => SupabaseClient(
  'https://example.supabase.co',
  'test-publishable-key',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

void _useViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpSection(
  WidgetTester tester, {
  required String role,
  required String section,
  required SafarRepository repository,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SectionPage(
          key: ValueKey('$role-$section-${identityHashCode(repository)}'),
          role: role,
          profile: {
            'id': 'profile-1',
            'full_name': 'Pengguna Uji',
            'role': role,
            'phone': '081200000000',
          },
          section: section,
          repository: repository,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enterVisible(
  WidgetTester tester,
  Finder finder,
  String text,
) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.enterText(finder, text);
  await tester.pumpAndSettle();
}

class _Stage3Repository extends SafarRepository {
  _Stage3Repository(super.client);

  Map<String, dynamic>? profileJamaah = {'id': 'j1'};
  List<Map<String, dynamic>> documents = [];
  Map<String, dynamic> paymentSummary = {};
  List<Map<String, dynamic>> payments = [];
  List<Map<String, dynamic>> terms = [];
  Map<String, dynamic> billingSummary = {};
  List<Map<String, dynamic>> travelAccounts = [];
  List<Map<String, dynamic>> jamaahList = [];

  Map<String, dynamic>? lastTransfer;
  String? createdPayload;
  Map<String, dynamic>? createdTerm;
  String? updatedTermId;
  Map<String, dynamic>? updatedTerm;
  final List<String> deletedTermIds = [];
  String? deleteError;
  String? createError;
  String? fileBucket;
  String? filePath;
  String? fileTravelId;
  final List<Map<String, dynamic>> fileUrlRequests = [];

  @override
  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async {
    switch ((role, section)) {
      case ('jamaah', 'Dokumen'):
        return {
          'summary': const {},
          'items': documents
              .map((item) => Map<String, dynamic>.from(item))
              .toList(),
        };
      case ('jamaah', 'Tagihan'):
        return {
          'summary': Map<String, dynamic>.from(paymentSummary),
          'items': payments
              .map((item) => Map<String, dynamic>.from(item))
              .toList(),
          'terms': terms.map((item) => Map<String, dynamic>.from(item)).toList(),
        };
      case ('platform_admin', 'Pengguna'):
        return {
          'summary': const {},
          'items': travelAccounts
              .map((item) => Map<String, dynamic>.from(item))
              .toList(),
        };
      case ('travel', 'Jamaah'):
        return {
          'summary': const {},
          'items': jamaahList
              .map((item) => Map<String, dynamic>.from(item))
              .toList(),
          'packages': const [],
        };
      default:
        return {'summary': const {}, 'items': const []};
    }
  }

  @override
  Future<Map<String, dynamic>?> jamaahForProfile(String profileId) async =>
      profileJamaah == null ? null : Map<String, dynamic>.from(profileJamaah!);

  @override
  Future<List<Map<String, dynamic>>> getPlatformTravelJamaah(
    String travelId,
  ) async => const [];

  @override
  Future<Map<String, dynamic>> loadTravelOperationalSummary(
    String travelId,
  ) async => {
    'jamaah': 4,
    'packages': 2,
    'pending_documents': 1,
    'pending_payments': 2,
  };

  @override
  Future<void> submitTransfer({
    required String jamaahId,
    required num remaining,
    required num amount,
    required String paymentType,
    String? installmentTermId,
    required String bankName,
    required String referenceNumber,
    required String fileName,
    required Uint8List bytes,
  }) async {
    lastTransfer = {
      'jamaahId': jamaahId,
      'remaining': remaining,
      'amount': amount,
      'paymentType': paymentType,
      'installmentTermId': installmentTermId,
      'bankName': bankName,
      'referenceNumber': referenceNumber,
      'fileName': fileName,
      'bytesLength': bytes.length,
    };
  }

  @override
  Future<String> createPrivateFileUrl(
    String bucket,
    String path, {
    String? travelId,
  }) async {
    fileBucket = bucket;
    filePath = path;
    fileTravelId = travelId;
    fileUrlRequests.add({
      'bucket': bucket,
      'path': path,
      'travelId': travelId,
    });
    return 'https://signed.example/legal';
  }

  @override
  Future<List<Map<String, dynamic>>> getInstallmentTerms(
    String jamaahId,
  ) async => terms
      .where((term) => term['jamaah_id'] == jamaahId)
      .map((term) => Map<String, dynamic>.from(term))
      .toList();

  @override
  Future<Map<String, dynamic>?> getJamaahBillingSummary(
    String jamaahId,
  ) async => billingSummary.isEmpty
      ? null
      : Map<String, dynamic>.from(billingSummary);

  @override
  Future<String> createInstallmentTerm({
    required String profileId,
    required Map<String, dynamic> payload,
  }) async {
    if (createError != null) throw StateError(createError!);
    createdPayload = profileId;
    createdTerm = Map<String, dynamic>.from(payload);
    terms.add({
      ...payload,
      'term_id': 'term-new',
      'verified_amount': 0,
      'pending_amount': 0,
      'remaining_amount': payload['amount'],
      'status': 'unpaid',
    });
    return 'term-new';
  }

  @override
  Future<void> updateInstallmentTerm({
    required String termId,
    required Map<String, dynamic> payload,
  }) async {
    updatedTermId = termId;
    updatedTerm = Map<String, dynamic>.from(payload);
    for (final term in terms) {
      if ((term['term_id'] ?? term['id']) == termId) {
        term['term_number'] = payload['term_number'];
        term['title'] = payload['title'];
        term['target_amount'] = payload['amount'];
        term['amount'] = payload['amount'];
        term['due_date'] = payload['due_date'];
        term['notes'] = payload['notes'];
        term['remaining_amount'] = payload['amount'];
      }
    }
  }

  @override
  Future<void> deleteInstallmentTerm({required String termId}) async {
    if (deleteError != null) throw StateError(deleteError!);
    deletedTermIds.add(termId);
    terms.removeWhere((term) => (term['term_id'] ?? term['id']) == termId);
  }
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(super.client);

  String? registerError;
  Map<String, String>? lastRegister;

  @override
  Future<void> register({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    if (registerError != null) throw AuthException(registerError!);
    lastRegister = {
      'email': email,
      'password': password,
      'fullName': fullName,
      'phone': phone,
    };
  }
}

Map<String, dynamic> _validTermPayload() => {
  'jamaah_id': 'j1',
  'term_number': 1,
  'title': 'Uang Muka',
  'amount': 5000000,
  'due_date': '2027-01-15',
  'notes': 'DP',
};

Map<String, dynamic> _term({
  required String id,
  required int number,
  required String title,
  required num target,
  num verified = 0,
  num pending = 0,
  String? status,
  String dueDate = '2027-01-15',
}) {
  final remaining = target - verified;
  return {
    'term_id': id,
    'jamaah_id': 'j1',
    'term_number': number,
    'title': title,
    'target_amount': target,
    'verified_amount': verified,
    'pending_amount': pending,
    'remaining_amount': remaining < 0 ? 0 : remaining,
    'status':
        status ??
        calculateTermStatus(
          targetAmount: target,
          verifiedAmount: verified,
          pendingAmount: pending,
          dueDate: dueDate,
          currentDateStr: '2026-12-23',
        ),
    'due_date': dueDate,
  };
}

void main() {
  group('Validasi termin cicilan Tahap 3', () {
    test('calculateTermStatus: paid, pending, overdue, unpaid', () {
      expect(
        calculateTermStatus(
          targetAmount: 1000,
          verifiedAmount: 1000,
          dueDate: '2020-01-01',
          currentDateStr: '2026-12-23',
        ),
        'paid',
      );
      expect(
        calculateTermStatus(
          targetAmount: 1000,
          verifiedAmount: 200,
          pendingAmount: 100,
          dueDate: '2020-01-01',
          currentDateStr: '2026-12-23',
        ),
        'pending',
      );
      expect(
        calculateTermStatus(
          targetAmount: 1000,
          verifiedAmount: 200,
          dueDate: '2026-12-22',
          currentDateStr: '2026-12-23',
        ),
        'overdue',
      );
      expect(
        calculateTermStatus(
          targetAmount: 1000,
          verifiedAmount: 200,
          dueDate: '2026-12-23',
          currentDateStr: '2026-12-23',
        ),
        'unpaid',
      );
    });

    test('validateTermInput mengikuti pesan web untuk setiap kolom', () {
      expect(validateTermInput(_validTermPayload()), isEmpty);

      final empty = validateTermInput(const <String, dynamic>{});
      expect(empty, contains('ID Jamaah wajib diisi.'));
      expect(
        empty,
        contains('Nomor urut termin harus berupa bilangan bulat positif (>= 1).'),
      );
      expect(empty, contains('Judul termin cicilan wajib diisi.'));
      expect(empty, contains('Nominal target termin harus lebih besar dari Rp 0.'));
      expect(
        empty,
        contains(
          'Tanggal jatuh tempo wajib diisi dengan format YYYY-MM-DD yang valid.',
        ),
      );

      expect(
        validateTermInput({..._validTermPayload(), 'term_number': 1.5}),
        contains('Nomor urut termin harus berupa bilangan bulat positif (>= 1).'),
      );
      expect(
        validateTermInput({..._validTermPayload(), 'amount': 0}),
        contains('Nominal target termin harus lebih besar dari Rp 0.'),
      );
      expect(
        validateTermInput({..._validTermPayload(), 'due_date': '15/01/2027'}),
        contains(
          'Tanggal jatuh tempo wajib diisi dengan format YYYY-MM-DD yang valid.',
        ),
      );
    });

    test('sanitizeInstallmentTermPayload menyaring kolom dan memvalidasi', () {
      final clean = sanitizeInstallmentTermPayload({
        ..._validTermPayload(),
        'jamaah_id': ' j1 ',
        'title': ' Uang Muka ',
        'notes': ' DP ',
        'created_by': 'admin-palsu',
        'status': 'paid',
        'verified_amount': 999,
      });
      expect(clean, {
        'jamaah_id': 'j1',
        'term_number': 1,
        'title': 'Uang Muka',
        'amount': 5000000,
        'due_date': '2027-01-15',
        'notes': 'DP',
      });
      final emptyNotes = sanitizeInstallmentTermPayload({
        ..._validTermPayload(),
        'notes': '   ',
      });
      expect(emptyNotes['notes'], isNull);
      expect(
        () => sanitizeInstallmentTermPayload({..._validTermPayload(), 'amount': 0}),
        throwsArgumentError,
      );
    });

    test('validatePaymentAgainstTerm memakai sisa efektif dan format rupiah', () {
      final term = _term(
        id: 't1',
        number: 1,
        title: 'DP',
        target: 10000000,
        verified: 2000000,
        pending: 1000000,
      );
      expect(validatePaymentAgainstTerm(term: term, paymentAmount: 7000000), isNull);
      expect(
        validatePaymentAgainstTerm(term: term, paymentAmount: 7500000),
        'Nominal pembayaran (Rp 7.500.000) melebihi sisa kewajiban termin ini '
        '(Rp 7.000.000).',
      );
      expect(
        validatePaymentAgainstTerm(term: term, paymentAmount: 0),
        'Nominal pembayaran harus lebih besar dari Rp 0.',
      );
      expect(
        validatePaymentAgainstTerm(term: null, paymentAmount: 100),
        isNull,
      );
      expect(effectiveTermRemaining(term), 7000000);
      expect(
        effectiveTermRemaining({...term, 'pending_amount': 20000000}),
        0,
      );
    });

    test('mapInstallmentTerm memetakan view dan fallback status', () {
      final mapped = mapInstallmentTerm({
        'term_id': 't1',
        'jamaah_id': 'j1',
        'term_number': 2,
        'title': 'Cicilan 2',
        'target_amount': 5000000,
        'verified_amount': 1000000,
        'pending_amount': 0,
        'due_date': '2020-01-01',
      });
      expect(mapped['id'], 't1');
      expect(mapped['term_id'], 't1');
      expect(mapped['term_number'], 2);
      expect(mapped['nomor_termin'], 2);
      expect(mapped['target_amount'], 5000000);
      expect(mapped['nominal_target'], 5000000);
      expect(mapped['amount'], 5000000);
      expect(mapped['remaining_amount'], 4000000);
      expect(mapped['sisa_kewajiban'], 4000000);
      expect(mapped['status'], 'overdue');
      final fallbackTitle = mapInstallmentTerm({'id': 't2', 'target_amount': 100});
      expect(fallbackTitle['title'], 'Termin');
      expect(fallbackTitle['term_number'], 1);
      expect(fallbackTitle['status'], anyOf('unpaid', 'overdue', 'pending'));
    });

    test('nomor termin berikutnya, jatuh tempo WIB, dan batas alokasi', () {
      expect(nextInstallmentTermNumber(const []), 1);
      expect(
        nextInstallmentTermNumber([
          {'term_number': 1},
          {'term_number': 3},
        ]),
        4,
      );
      expect(
        jakartaDateString(now: DateTime.utc(2026, 12, 23, 20)),
        '2026-12-24',
      );
      expect(
        defaultInstallmentDueDate(now: DateTime.utc(2026, 12, 23, 20)),
        '2027-01-23',
      );
      expect(
        maxSchedulableInstallmentAmount(
          terms: [
            {'target_amount': 10000000, 'verified_amount': 2000000, 'pending_amount': 1000000},
          ],
          packagePrice: 30000000,
          totalTerbayar: 3000000,
          pendingVerifikasi: 1000000,
          sisaTagihan: 27000000,
          statusPembayaran: 'Belum Lunas',
        ),
        19000000,
      );
      expect(
        maxSchedulableInstallmentAmount(
          terms: [],
          packagePrice: 30000000,
          totalTerbayar: 30000000,
          pendingVerifikasi: 0,
          sisaTagihan: 0,
          statusPembayaran: 'Lunas',
        ),
        0,
      );
      expect(
        maxSchedulableInstallmentAmount(
          terms: [
            {'target_amount': 10000000, 'verified_amount': 0, 'pending_amount': 0, 'remaining_amount': 10000000},
          ],
          packagePrice: 0,
          totalTerbayar: 0,
          pendingVerifikasi: 2000000,
          sisaTagihan: 15000000,
          statusPembayaran: 'Belum Lunas',
        ),
        3000000,
      );
    });
  });

  group('Validasi repository & auth Tahap 3', () {
    test('registrasi menolak input tidak valid sebelum memanggil jaringan', () async {
      final auth = AuthController(_testClient());
      addTearDown(auth.dispose);
      await expectLater(
        auth.register(
          email: 'bukan-email',
          password: 'rahasia',
          fullName: 'Budi',
          phone: '081234567890',
        ),
        throwsA(isA<AuthException>()),
      );
      await expectLater(
        auth.register(
          email: 'budi@example.com',
          password: '',
          fullName: 'Budi',
          phone: '081234567890',
        ),
        throwsA(isA<AuthException>()),
      );
      await expectLater(
        auth.register(
          email: 'budi@example.com',
          password: 'rahasia',
          fullName: ' ',
          phone: '081234567890',
        ),
        throwsA(isA<AuthException>()),
      );
      await expectLater(
        auth.register(
          email: 'budi@example.com',
          password: 'rahasia',
          fullName: 'Budi',
          phone: '12',
        ),
        throwsA(isA<AuthException>()),
      );
    });

    test('submitTransfer memvalidasi tipe, nominal, bank, format, dan ukuran', () async {
      final repository = SafarRepository(_testClient());
      final bytes = Uint8List.fromList([1, 2, 3]);
      Future<void> submit({
        String type = 'installment',
        num amount = 50000,
        String bank = 'BSI',
        String reference = 'REF-1',
        String fileName = 'bukti.pdf',
        Uint8List? data,
      }) {
        return repository.submitTransfer(
          jamaahId: 'j1',
          remaining: 100000,
          amount: amount,
          paymentType: type,
          bankName: bank,
          referenceNumber: reference,
          fileName: fileName,
          bytes: data ?? bytes,
        );
      }

      await expectLater(submit(type: 'lain'), throwsArgumentError);
      await expectLater(
        submit(amount: 150000),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'Nominal tidak boleh melebihi sisa tagihan.',
          ),
        ),
      );
      await expectLater(
        submit(type: 'full', amount: 90000),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'Bayar penuh harus sama persis dengan sisa tagihan (Rp 100.000).',
          ),
        ),
      );
      await expectLater(
        submit(bank: '  '),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'Nama bank dan nomor referensi wajib diisi.',
          ),
        ),
      );
      await expectLater(
        submit(fileName: 'bukti.gif'),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'Bukti pembayaran harus JPG, PNG, atau PDF.',
          ),
        ),
      );
      await expectLater(
        submit(data: Uint8List(5 * 1024 * 1024 + 1)),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'Ukuran bukti pembayaran maksimal 5 MB.',
          ),
        ),
      );
    });

    test('uploadDocument memvalidasi jenis, format, dan batas 5MB', () async {
      final repository = SafarRepository(_testClient());
      Future<void> upload(String fileName, Uint8List bytes) =>
          repository.uploadDocument(
            jamaahId: 'j1',
            documentType: 'ktp',
            fileName: fileName,
            bytes: bytes,
          );

      await expectLater(
        upload('ktp.exe', Uint8List(1)),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'Dokumen harus berformat JPG, PNG, atau PDF.',
          ),
        ),
      );
      await expectLater(
        upload('ktp.pdf', Uint8List(5 * 1024 * 1024 + 1)),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'Ukuran berkas melebihi batas 5MB. Silakan kompres atau pilih '
                'berkas lain.',
          ),
        ),
      );
    });

    test('createPrivateFileUrl memvalidasi bucket, path, UUID, dan prefix Travel', () async {
      final repository = SafarRepository(_testClient());
      Future<String> url(
        String bucket,
        String path, {
        String? travelId,
      }) => repository.createPrivateFileUrl(bucket, path, travelId: travelId);

      await expectLater(url('bucket-lain', 'a.pdf'), throwsArgumentError);
      await expectLater(url('travel-assets', '   '), throwsArgumentError);
      await expectLater(url('documents', '../a.pdf'), throwsArgumentError);
      await expectLater(
        url('travel-assets', 'https://contoh.id/a.pdf'),
        throwsArgumentError,
      );
      await expectLater(
        url('travel-assets', '$_travelId/legal.pdf', travelId: 'bukan-uuid'),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'ID Travel tidak valid.',
          ),
        ),
      );
      await expectLater(
        url(
          'travel-assets',
          '22222222-2222-4222-8222-222222222222/legal.pdf',
          travelId: _travelId,
        ),
        throwsA(
          isA<ArgumentError>().having(
            (error) => error.message,
            'message',
            'Path dokumen legalitas tidak sesuai dengan Travel terkait.',
          ),
        ),
      );
      expect(InputValidation.isUuid(_travelId), isTrue);
      expect(InputValidation.isUuid('123'), isFalse);
    });

    test('helper instalment & billing menolak id kosong sebelum query', () async {
      final repository = SafarRepository(_testClient());
      await expectLater(repository.getInstallmentTerms(' '), throwsArgumentError);
      await expectLater(
        repository.getJamaahBillingSummary(' '),
        throwsArgumentError,
      );
      await expectLater(
        repository.createInstallmentTerm(
          profileId: 'p1',
          payload: {..._validTermPayload(), 'term_number': 0},
        ),
        throwsArgumentError,
      );
      await expectLater(
        repository.updateInstallmentTerm(
          termId: ' ',
          payload: _validTermPayload(),
        ),
        throwsArgumentError,
      );
      await expectLater(
        repository.updateInstallmentTerm(
          termId: 't1',
          payload: {..._validTermPayload(), 'amount': 0},
        ),
        throwsArgumentError,
      );
      await expectLater(
        repository.deleteInstallmentTerm(termId: ' '),
        throwsArgumentError,
      );
    });

    test('travelLogoUrl membentuk URL publik travel-logos', () {
      final repository = SafarRepository(_testClient());
      final url = repository.travelLogoUrl('logos/travel.png');
      expect(url, isNotNull);
      expect(url, contains('travel-logos'));
      expect(url, contains('logos/travel.png'));
      expect(repository.travelLogoUrl('  '), isNull);
    });
  });

  group('UI Tahap 3', () {
    testWidgets('Login membuka Register dan pendaftaran akun jamaah berhasil', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1400));
      final auth = _FakeAuthController(_testClient());
      addTearDown(auth.dispose);

      await tester.pumpWidget(
        MaterialApp(home: LoginPage(authController: auth)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Belum punya akun?'), findsOneWidget);

      await _tapVisible(tester, find.byKey(const Key('open-register-page')));
      expect(find.byType(RegisterPage), findsOneWidget);
      expect(find.text('Daftar Akun Baru'), findsOneWidget);

      await _enterVisible(
        tester,
        find.byKey(const Key('register-full-name')),
        'Budi Santoso',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('register-phone')),
        '081234567890',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('register-email')),
        'Budi@Example.com ',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('register-password')),
        'rahasia123',
      );
      await _tapVisible(tester, find.byKey(const Key('register-submit-button')));

      expect(find.text('Pendaftaran berhasil!'), findsOneWidget);
      expect(find.textContaining('Silakan masuk menggunakan email'), findsOneWidget);
      expect(auth.lastRegister, {
        'email': 'Budi@Example.com ',
        'password': 'rahasia123',
        'fullName': 'Budi Santoso',
        'phone': '081234567890',
      });

      await _tapVisible(
        tester,
        find.byKey(const Key('register-success-login-button')),
      );
      expect(find.byType(LoginPage), findsOneWidget);
    });

    testWidgets('Register memvalidasi field wajib dan memetakan email terdaftar', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1400));
      final auth = _FakeAuthController(_testClient());
      addTearDown(auth.dispose);

      await tester.pumpWidget(
        MaterialApp(home: RegisterPage(authController: auth)),
      );
      await tester.pumpAndSettle();

      await _tapVisible(tester, find.byKey(const Key('register-submit-button')));
      expect(find.text('Nama lengkap wajib diisi.'), findsOneWidget);
      expect(
        find.text('Nomor telepon / WhatsApp wajib diisi.'),
        findsOneWidget,
      );
      expect(find.text('Alamat email wajib diisi.'), findsOneWidget);
      expect(find.text('Kata sandi wajib diisi.'), findsOneWidget);

      auth.registerError = 'User already registered';
      await _enterVisible(
        tester,
        find.byKey(const Key('register-full-name')),
        'Budi Santoso',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('register-phone')),
        '081234567890',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('register-email')),
        'budi@example.com',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('register-password')),
        'rahasia123',
      );
      await _tapVisible(tester, find.byKey(const Key('register-submit-button')));
      expect(
        find.text(
          'Email sudah terdaftar. Silakan masuk menggunakan akun Anda.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Dokumen jamaah: tombol buka & unggah/ganti tersedia untuk semua status', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1400));
      final repository = _Stage3Repository(_testClient())
        ..documents = [
          {
            'document_type': 'ktp',
            'status': 'Lengkap',
            'file_path': 'j1/ktp.pdf',
            'notes': 'Sudah sesuai',
            'jamaah_id': 'j1',
          },
          {
            'document_type': 'kk',
            'status': 'Ditolak',
            'file_path': 'j1/kk.pdf',
            'notes': 'Buram',
            'jamaah_id': 'j1',
          },
          {
            'document_type': 'passport',
            'status': 'Belum Ada',
            'jamaah_id': 'j1',
          },
          {
            'document_type': 'foto',
            'status': 'Menunggu Verifikasi',
            'file_path': 'j1/foto.jpg',
            'jamaah_id': 'j1',
          },
        ];

      await _pumpSection(
        tester,
        role: 'jamaah',
        section: 'Dokumen',
        repository: repository,
      );

      expect(find.byKey(const Key('document-open-ktp')), findsOneWidget);
      expect(find.byKey(const Key('document-upload-ktp')), findsOneWidget);
      expect(find.byKey(const Key('document-open-kk')), findsOneWidget);
      expect(find.byKey(const Key('document-upload-kk')), findsOneWidget);
      expect(find.byKey(const Key('document-open-passport')), findsNothing);
      expect(find.byKey(const Key('document-upload-passport')), findsOneWidget);
      expect(find.byKey(const Key('document-open-foto')), findsOneWidget);
      expect(find.byKey(const Key('document-upload-foto')), findsOneWidget);
    });

    testWidgets('Detail Travel Platform Admin: logo/PPIU/PIHK/deskripsi/pemilik/legalitas', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 2200));
      final repository = _Stage3Repository(_testClient())
        ..travelAccounts = [
          {
            'id': _travelId,
            'name': 'Safar Travel Nusantara',
            'slug': 'safar-travel',
            'verification_status': 'verified',
            'description': 'Biro resmi haji dan umroh.',
            'ppiu_number': 'PPIU-777',
            'pihk_number': 'PIHK-888',
            'address': 'Jl. Merdeka 1',
            'phone': '0811111111',
            'email': 'halo@safar.id',
            'legal_doc_path': '$_travelId/legalitas.pdf',
            'verified_at': '2026-12-01T00:00:00Z',
            'created_at': '2026-12-01T00:00:00Z',
            'jamaah_count': 4,
            'package_count': 2,
            'owner': {
              'full_name': 'Hasan Owner',
              'phone': '081299998888',
              'role': 'travel',
            },
          },
        ];

      await _pumpSection(
        tester,
        role: 'platform_admin',
        section: 'Pengguna',
        repository: repository,
      );

      await _tapVisible(tester, find.text('Detail'));
      expect(find.text('Status: Terverifikasi'), findsOneWidget);
      expect(find.text('Slug: safar-travel'), findsOneWidget);
      expect(find.text('Nomor PPIU: PPIU-777'), findsOneWidget);
      expect(find.text('Nomor PIHK: PIHK-888'), findsOneWidget);
      expect(find.text('Biro resmi haji dan umroh.'), findsOneWidget);
      expect(find.text('Pemilik: Hasan Owner'), findsOneWidget);
      expect(find.text('Telepon Pemilik: 081299998888'), findsOneWidget);
      expect(find.text('Role Akun: travel'), findsOneWidget);
      expect(find.textContaining('Terverifikasi Pada:'), findsOneWidget);
      expect(
        find.text('Buka Dokumen Legalitas (Signed URL)'),
        findsOneWidget,
      );
      expect(find.text('Tangguhkan Travel'), findsOneWidget);

      await _tapVisible(tester, find.byKey(const Key('open-legal-document')));
      expect(repository.fileBucket, 'travel-assets');
      expect(repository.filePath, '$_travelId/legalitas.pdf');
      expect(repository.fileTravelId, _travelId);
    });

    testWidgets('Transfer cicilan: default termin pertama belum lunas, kuota efektif, bank BSI', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1600));
      final repository = _Stage3Repository(_testClient())
        ..terms = [
          _term(
            id: 'term-1',
            number: 1,
            title: 'DP Lunas',
            target: 10000000,
            verified: 10000000,
            status: 'paid',
          ),
          _term(
            id: 'term-2',
            number: 2,
            title: 'Cicilan Kedua',
            target: 10000000,
            verified: 2000000,
            pending: 1000000,
            status: 'unpaid',
          ),
        ]
        ..paymentSummary = {'sisa_tagihan': 18000000}
        ..payments = const [];

      await _pumpSection(
        tester,
        role: 'jamaah',
        section: 'Tagihan',
        repository: repository,
      );
      await _tapVisible(
        tester,
        find.byKey(const Key('open-transfer-payment-dialog')),
      );

      expect(find.text('Ajukan pembayaran'), findsOneWidget);
      final amountField = tester.widget<TextField>(
        find.byKey(const Key('transfer-amount-field')),
      );
      expect(amountField.controller?.text, '7000000');
      expect(find.textContaining('Termin #2: Cicilan Kedua'), findsWidgets);
      expect(
        find.textContaining('Target: Rp 10.000.000 · Terbayar Sah: Rp 2.000.000'),
        findsOneWidget,
      );

      await _enterVisible(
        tester,
        find.byKey(const Key('transfer-amount-field')),
        '7500000',
      );
      await _tapVisible(tester, find.byKey(const Key('transfer-submit-button')));
      expect(
        find.textContaining('melebihi sisa kewajiban termin ini'),
        findsOneWidget,
      );
      expect(repository.lastTransfer, isNull);
      await _tapVisible(tester, find.text('Batal'));
      expect(find.text('Ajukan pembayaran'), findsNothing);
    });

    testWidgets('Transfer penuh dan tanpa termin mengirim installmentTermId null', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 1600));
      final repository = _Stage3Repository(_testClient());
      late BuildContext hostContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Alur 1: cicilan bebas (tanpa termin) dengan pilihan bank Mandiri.
      var resultFuture = showDialog<String>(
        context: hostContext,
        builder: (_) => TransferPaymentDialog(
          repository: repository,
          profileId: 'profile-1',
          remaining: 5000000,
          terms: const [],
          pickProof: () async => TransferProof(
            name: 'bukti.png',
            bytes: Uint8List.fromList([9, 8, 7]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Belum Ada Jadwal Termin Cicilan Aktif'),
        findsOneWidget,
      );
      await _tapVisible(tester, find.byKey(const Key('transfer-bank-select')));
      await tester.tap(find.textContaining('Bank Mandiri - No. Rek').last);
      await tester.pumpAndSettle();
      await _enterVisible(
        tester,
        find.byKey(const Key('transfer-amount-field')),
        '1500000',
      );
      await _tapVisible(tester, find.byKey(const Key('transfer-proof-picker')));
      await _enterVisible(
        tester,
        find.byKey(const Key('transfer-reference-field')),
        'REF-MANDIRI',
      );
      await _tapVisible(tester, find.byKey(const Key('transfer-submit-button')));
      expect(
        await resultFuture,
        'Pengajuan tersimpan, menunggu verifikasi Travel.',
      );
      expect(repository.lastTransfer?['paymentType'], 'installment');
      expect(repository.lastTransfer?['installmentTermId'], isNull);
      expect(repository.lastTransfer?['bankName'], 'Bank Mandiri');
      expect(repository.lastTransfer?['amount'], 1500000);

      // Alur 2: cicilan dengan termin terpilih (default termin belum lunas).
      repository.lastTransfer = null;
      resultFuture = showDialog<String>(
        context: hostContext,
        builder: (_) => TransferPaymentDialog(
          repository: repository,
          profileId: 'profile-1',
          remaining: 5000000,
          terms: [
            _term(
              id: 'term-1',
              number: 1,
              title: 'DP',
              target: 2000000,
              status: 'unpaid',
            ),
          ],
          pickProof: () async => TransferProof(
            name: 'bukti.jpg',
            bytes: Uint8List.fromList([1, 2]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final termAmountField = tester.widget<TextField>(
        find.byKey(const Key('transfer-amount-field')),
      );
      expect(termAmountField.controller?.text, '2000000');
      expect(find.textContaining('Termin #1: DP'), findsWidgets);
      await _tapVisible(tester, find.byKey(const Key('transfer-proof-picker')));
      await _enterVisible(
        tester,
        find.byKey(const Key('transfer-reference-field')),
        'REF-TERMIN',
      );
      await _tapVisible(tester, find.byKey(const Key('transfer-submit-button')));
      await resultFuture;
      expect(repository.lastTransfer?['paymentType'], 'installment');
      expect(repository.lastTransfer?['installmentTermId'], 'term-1');
      expect(repository.lastTransfer?['amount'], 2000000);
      expect(
        repository.lastTransfer?['bankName'],
        'Bank Syariah Indonesia (BSI)',
      );

      // Alur 3: bayar penuh, nominal otomatis sama dengan sisa tagihan.
      repository.lastTransfer = null;
      resultFuture = showDialog<String>(
        context: hostContext,
        builder: (_) => TransferPaymentDialog(
          repository: repository,
          profileId: 'profile-1',
          remaining: 5000000,
          terms: [
            _term(
              id: 'term-1',
              number: 1,
              title: 'DP',
              target: 2000000,
              status: 'unpaid',
            ),
          ],
          pickProof: () async => TransferProof(
            name: 'bukti.jpg',
            bytes: Uint8List.fromList([1, 2]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const Key('transfer-type-select')));
      await tester.tap(find.text('Bayar Penuh (Pelunasan total)').last);
      await tester.pumpAndSettle();
      final fullAmount = tester.widget<TextField>(
        find.byKey(const Key('transfer-amount-field')),
      );
      expect(fullAmount.controller?.text, '5000000');
      expect(fullAmount.enabled, isFalse);
      await _tapVisible(tester, find.byKey(const Key('transfer-submit-button')));
      expect(find.text('Bukti transfer wajib diunggah.'), findsOneWidget);
      await _tapVisible(tester, find.byKey(const Key('transfer-proof-picker')));
      await _enterVisible(
        tester,
        find.byKey(const Key('transfer-reference-field')),
        'REF-FULL',
      );
      await _tapVisible(tester, find.byKey(const Key('transfer-submit-button')));
      await resultFuture;
      expect(repository.lastTransfer?['paymentType'], 'full');
      expect(repository.lastTransfer?['installmentTermId'], isNull);
      expect(repository.lastTransfer?['amount'], 5000000);
    });

    testWidgets('Termin cicilan Travel: daftar, validasi, tambah, edit, dan hapus', (
      tester,
    ) async {
      _useViewport(tester, const Size(420, 2200));
      final repository = _Stage3Repository(_testClient())
        ..jamaahList = [
          {
            'id': 'j1',
            'profile_id': 'jp-1',
            'travel_id': 'travel-1',
            'nik': '3201010101010001',
            'status': 'Dokumen Diproses',
            'package_id': 'pkg-1',
            'profiles': {'full_name': 'Budi Jamaah'},
            'packages': {
              'name': 'Umrah 9 Hari',
              'price': 30000000,
              'departure_date': '2027-02-01',
              'return_date': '2027-02-10',
            },
          },
        ]
        ..terms = [
          _term(
            id: 'term-1',
            number: 1,
            title: 'DP',
            target: 10000000,
            status: 'unpaid',
          ),
        ]
        ..billingSummary = {
          'jamaah_id': 'j1',
          'total_terbayar': 0,
          'pending_verifikasi': 0,
          'sisa_tagihan': 20000000,
          'status_pembayaran': 'Belum Lunas',
        };

      await _pumpSection(
        tester,
        role: 'travel',
        section: 'Jamaah',
        repository: repository,
      );

      await _tapVisible(tester, find.byKey(const Key('jamaah-terms-j1')));
      expect(find.text('Termin Cicilan'), findsOneWidget);
      expect(find.text('0 dari 1 Termin Lunas'), findsOneWidget);
      expect(
        find.text('Maks. Alokasi Termin Baru: Rp 20.000.000'),
        findsOneWidget,
      );
      expect(find.text('Termin #1 · DP'), findsOneWidget);

      await _tapVisible(tester, find.byKey(const Key('add-installment-term')));
      expect(find.byKey(const Key('installment-term-form')), findsOneWidget);
      final numberField = tester.widget<TextField>(
        find.byKey(const Key('term-number-field')),
      );
      expect(numberField.controller?.text, '2');
      final titleField = tester.widget<TextField>(
        find.byKey(const Key('term-title-field')),
      );
      expect(titleField.controller?.text, 'Cicilan Tahap 2');
      final amountField = tester.widget<TextField>(
        find.byKey(const Key('term-amount-field')),
      );
      expect(amountField.controller?.text, '20000000');

      // Nomor duplikat ditolak.
      await _enterVisible(
        tester,
        find.byKey(const Key('term-number-field')),
        '1',
      );
      await _tapVisible(tester, find.byKey(const Key('save-term-button')));
      expect(
        find.textContaining('Nomor termin #1 sudah digunakan untuk jamaah ini'),
        findsOneWidget,
      );
      expect(repository.createdTerm, isNull);

      // Nominal melebihi batas alokasi ditolak.
      await _enterVisible(
        tester,
        find.byKey(const Key('term-number-field')),
        '2',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('term-amount-field')),
        '25000000',
      );
      await _tapVisible(tester, find.byKey(const Key('save-term-button')));
      expect(
        find.textContaining(
          'melebihi sisa alokasi tagihan yang diperbolehkan (Rp 20.000.000)',
        ),
        findsOneWidget,
      );
      expect(repository.createdTerm, isNull);

      // Simpan termin valid.
      await _enterVisible(
        tester,
        find.byKey(const Key('term-amount-field')),
        '20000000',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('term-due-date-field')),
        '2027-02-01',
      );
      await _enterVisible(
        tester,
        find.byKey(const Key('term-notes-field')),
        'Tahap kedua',
      );
      await _tapVisible(tester, find.byKey(const Key('save-term-button')));
      expect(repository.createdPayload, 'profile-1');
      expect(repository.createdTerm, {
        'jamaah_id': 'j1',
        'term_number': 2,
        'title': 'Cicilan Tahap 2',
        'amount': 20000000,
        'due_date': '2027-02-01',
        'notes': 'Tahap kedua',
      });
      expect(find.textContaining('berhasil ditambahkan'), findsOneWidget);
      expect(find.text('0 dari 2 Termin Lunas'), findsOneWidget);
      expect(find.text('Termin #2 · Cicilan Tahap 2'), findsOneWidget);
      expect(find.byKey(const Key('installment-term-form')), findsNothing);

      // Edit termin.
      await _tapVisible(tester, find.byKey(const Key('edit-term-term-new')));
      await _enterVisible(
        tester,
        find.byKey(const Key('term-title-field')),
        'Cicilan Tahap 2 Revisi',
      );
      await _tapVisible(tester, find.byKey(const Key('save-term-button')));
      expect(repository.updatedTermId, 'term-new');
      expect(repository.updatedTerm?['title'], 'Cicilan Tahap 2 Revisi');
      expect(find.textContaining('berhasil diperbarui'), findsOneWidget);
      expect(find.text('Termin #2 · Cicilan Tahap 2 Revisi'), findsOneWidget);

      // Hapus termin yang masih memiliki pembayaran aktif ditolak server.
      repository.deleteError =
          'Termin tidak dapat dihapus karena memiliki 1 transaksi pembayaran '
          'terhubung.';
      await _tapVisible(tester, find.byKey(const Key('delete-term-term-1')));
      await _tapVisible(tester, find.widgetWithText(FilledButton, 'Hapus'));
      expect(
        find.textContaining(
          'Termin tidak dapat dihapus karena memiliki 1 transaksi pembayaran '
          'terhubung.',
        ),
        findsOneWidget,
      );
      expect(repository.deletedTermIds, isEmpty);

      // Setelah tidak ada transaksi aktif, termin dapat dihapus.
      repository.deleteError = null;
      await _tapVisible(tester, find.byKey(const Key('delete-term-term-1')));
      await _tapVisible(tester, find.widgetWithText(FilledButton, 'Hapus'));
      expect(repository.deletedTermIds, ['term-1']);
      expect(find.textContaining('berhasil dihapus'), findsOneWidget);
      expect(find.text('0 dari 1 Termin Lunas'), findsOneWidget);
      expect(find.text('Termin #1 · DP'), findsNothing);
    });
  });
}
