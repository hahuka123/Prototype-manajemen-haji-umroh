import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/validation/booking_payload.dart';
import 'package:mobile/core/validation/input_validation.dart';
import 'package:mobile/core/validation/profile_payload.dart';
import 'package:mobile/data/repositories/safar_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _traveler({
  String fullName = 'Ahmad Fauzi',
  String nik = '3201123456780001',
  String birthDate = '1990-05-15',
  String gender = 'Laki-laki',
  String phone = '081234567890',
  bool isPrimary = true,
}) => {
  'full_name': fullName,
  'nik': nik,
  'passport_number': 'A1234567',
  'birth_date': birthDate,
  'gender': gender,
  'phone': phone,
  'address': 'Jl. Merpati No. 12',
  'relationship': '',
  'is_primary': isPrimary,
};

SafarRepository _repository() {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-publishable-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(client.dispose);
  return SafarRepository(client);
}

void main() {
  group('validasi profil dan booking', () {
    test('nama lengkap wajib diisi minimal 2 karakter', () {
      expect(InputValidation.fullName('   '), 'Nama lengkap wajib diisi.');
      expect(InputValidation.fullName('A'), 'Nama lengkap minimal 2 karakter.');
      expect(InputValidation.fullName('Ahmad Fauzi'), isNull);
    });

    test('nomor telepon menerima 9-16 digit dan menolak format lain', () {
      expect(
        InputValidation.phoneNumber(''),
        'Nomor telepon / WhatsApp wajib diisi.',
      );
      expect(InputValidation.phoneNumber('12345'), isNotNull);
      expect(InputValidation.phoneNumber('0812-3456-7890'), isNull);
      expect(InputValidation.phoneNumber('+62 812 3456 7890'), isNull);
      expect(InputValidation.phoneNumber('12345678901234567'), isNotNull);
    });

    test('NIK wajib 16 digit angka', () {
      expect(InputValidation.nik('320112345678000'), isNotNull);
      expect(InputValidation.nik('320112345678000a'), isNotNull);
      expect(InputValidation.nik('3201123456780001'), isNull);
    });

    test('jenis kelamin hanya Laki-laki atau Perempuan', () {
      expect(InputValidation.gender('Laki-laki'), isNull);
      expect(InputValidation.gender('Perempuan'), isNull);
      expect(InputValidation.gender('Lainnya'), isNotNull);
      expect(InputValidation.gender(null), isNotNull);
    });

    test('tanggal lahir memvalidasi format dan batas hari ini', () {
      final today = DateTime(2026, 12, 18);
      expect(InputValidation.birthDate(''), isNull);
      expect(
        InputValidation.birthDate('', required: true),
        'Tanggal lahir wajib diisi.',
      );
      expect(InputValidation.birthDate('2023-02-31'), isNotNull);
      expect(InputValidation.birthDate('1990-05-15', today: today), isNull);
      expect(
        InputValidation.birthDate('2099-12-31', today: today),
        'Tanggal lahir tidak boleh di masa depan.',
      );
      expect(
        InputValidation.birthDate(
          '2026-12-18',
          mustBeBeforeToday: true,
          today: today,
        ),
        'Tanggal lahir harus sebelum hari ini.',
      );
      expect(
        InputValidation.birthDate(
          '2026-12-17',
          mustBeBeforeToday: true,
          today: today,
        ),
        isNull,
      );
    });
  });

  group('sanitizeProfilePayload', () {
    test('memetakan field sah ke profiles dan jamaah secara tepat', () {
      final payload = sanitizeProfilePayload({
        'nama_lengkap': 'Ahmad Fauzi',
        'no_telepon': '081234567890',
        'alamat': 'Jl. Merpati No. 12, Surabaya',
        'nomor_paspor': 'A1234567',
        'jenis_kelamin': 'Laki-laki',
        'tanggal_lahir': '1990-05-15',
      });

      expect(payload.profileData, {
        'full_name': 'Ahmad Fauzi',
        'phone': '081234567890',
      });
      expect(payload.jamaahData, {
        'phone': '081234567890',
        'address': 'Jl. Merpati No. 12, Surabaya',
        'passport_number': 'A1234567',
        'gender': 'Laki-laki',
        'birth_date': '1990-05-15',
      });
    });

    test('membuang field sensitif dari payload', () {
      final payload = sanitizeProfilePayload({
        'nama_lengkap': 'Hacker Jamaah',
        'no_telepon': '081234567899',
        'alamat': 'Jl. Rahasia',
        'role': 'admin',
        'status': 'Sudah Berangkat',
        'package_id': 'pkg-1',
        'paket_id': 'pkg-1',
        'profile_id': 'victim-profile-uuid',
        'id': 'victim-jamaah-uuid',
        'nik': '3201999999999999',
      });

      for (final key in [
        'role',
        'status',
        'package_id',
        'paket_id',
        'profile_id',
        'id',
        'nik',
      ]) {
        expect(payload.profileData.containsKey(key), isFalse);
        expect(payload.jamaahData.containsKey(key), isFalse);
      }
      expect(payload.profileData['full_name'], 'Hacker Jamaah');
    });

    test('paspor kosong dikonversi menjadi null', () {
      final payload = sanitizeProfilePayload({
        'nama_lengkap': 'Siti Aminah',
        'no_telepon': '081299998888',
        'nomor_paspor': '   ',
      });
      expect(payload.jamaahData.containsKey('passport_number'), isTrue);
      expect(payload.jamaahData['passport_number'], isNull);
    });
  });

  group('sanitizeBookingTravelers', () {
    test('menghasilkan array dengan field allowlist saja', () {
      final result = sanitizeBookingTravelers([
        {
          ..._traveler(),
          'full_name': '  Ahmad Fauzi  ',
          'passport_number': '  ',
          'address': '  Jl. Merpati No. 12  ',
          'role': 'admin',
          'status': 'approved',
          'order_id': 'order-palsu',
        },
      ]);

      expect(result, hasLength(1));
      expect(result.single.keys.toSet(), bookingTravelerKeys.toSet());
      expect(result.single['full_name'], 'Ahmad Fauzi');
      expect(result.single['passport_number'], isNull);
      expect(result.single['address'], 'Jl. Merpati No. 12');
      expect(result.single['relationship'], isNull);
      expect(result.single['is_primary'], isTrue);
      expect(result.single.containsKey('role'), isFalse);
      expect(result.single.containsKey('order_id'), isFalse);
    });

    test('menerima jamaah tambahan tanpa field opsional', () {
      final result = sanitizeBookingTravelers([
        _traveler(),
        {
          'full_name': 'Siti Aminah',
          'nik': '3201123456780002',
          'birth_date': '1992-01-10',
          'gender': 'Perempuan',
          'is_primary': false,
        },
      ], today: DateTime(2026, 12, 18));

      expect(result, hasLength(2));
      expect(result[1]['is_primary'], isFalse);
      expect(result[1]['passport_number'], isNull);
      expect(result[1]['phone'], isNull);
      expect(result[1]['address'], isNull);
    });

    test('menolak daftar kosong dan lebih dari 50 jamaah', () {
      expect(
        () => sanitizeBookingTravelers([]),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '${error.message}',
            'message',
            contains('minimal berisi 1 jamaah'),
          ),
        ),
      );
      final tooMany = List.generate(
        51,
        (index) => _traveler(
          nik: '320112345678${index.toString().padLeft(4, '0')}',
          isPrimary: index == 0,
        ),
      );
      expect(
        () => sanitizeBookingTravelers(tooMany),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '${error.message}',
            'message',
            contains('maksimal berisi 50 jamaah'),
          ),
        ),
      );
    });

    test('menolak NIK tidak valid, duplikat, dan jamaah utama ganda', () {
      expect(
        () => sanitizeBookingTravelers([_traveler(nik: '123')]),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '${error.message}',
            'message',
            contains('NIK jamaah ke-1 harus 16 digit angka'),
          ),
        ),
      );
      expect(
        () => sanitizeBookingTravelers([
          _traveler(),
          _traveler(isPrimary: false),
        ]),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '${error.message}',
            'message',
            contains('duplikat'),
          ),
        ),
      );
      expect(
        () => sanitizeBookingTravelers([
          _traveler(),
          _traveler(nik: '3201123456780002', isPrimary: true),
        ]),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '${error.message}',
            'message',
            contains('Hanya satu jamaah utama'),
          ),
        ),
      );
    });

    test('menolak tanggal lahir kosong, hari ini, dan masa depan', () {
      final today = DateTime(2026, 12, 18);
      expect(
        () =>
            sanitizeBookingTravelers([_traveler(birthDate: '')], today: today),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '${error.message}',
            'message',
            contains('Tanggal lahir jamaah ke-1 wajib diisi'),
          ),
        ),
      );
      expect(
        () => sanitizeBookingTravelers([
          _traveler(birthDate: '2026-12-18'),
        ], today: today),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '${error.message}',
            'message',
            contains('harus sebelum hari ini'),
          ),
        ),
      );
      expect(
        () => sanitizeBookingTravelers([
          _traveler(birthDate: '2099-01-01'),
        ], today: today),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('menolak jenis kelamin dan nomor telepon tidak valid', () {
      expect(
        () => sanitizeBookingTravelers([_traveler(gender: 'Lainnya')]),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '${error.message}',
            'message',
            contains('Jenis kelamin jamaah ke-1'),
          ),
        ),
      );
      expect(
        () => sanitizeBookingTravelers([_traveler(phone: '123')]),
        throwsA(
          isA<ArgumentError>().having(
            (error) => '${error.message}',
            'message',
            contains('Nomor telepon jamaah ke-1 tidak valid'),
          ),
        ),
      );
    });
  });

  group('SafarRepository validasi lokal', () {
    test(
      'createBookingRequest menolak paket kosong dan data tidak valid',
      () async {
        final repository = _repository();
        await expectLater(
          repository.createBookingRequest(packageId: ' ', travelers: []),
          throwsArgumentError,
        );
        await expectLater(
          repository.createBookingRequest(
            packageId: 'pkg-1',
            travelers: [_traveler(nik: '123')],
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'updateMyProfile menolak input tidak valid sebelum memanggil server',
      () async {
        final repository = _repository();
        await expectLater(
          repository.updateMyProfile(fullName: ' ', phone: '081234567890'),
          throwsArgumentError,
        );
        await expectLater(
          repository.updateMyProfile(fullName: 'Ahmad', phone: '12345'),
          throwsArgumentError,
        );
        await expectLater(
          repository.updateMyProfile(
            fullName: 'Ahmad',
            phone: '081234567890',
            birthDate: '2099-12-31',
          ),
          throwsArgumentError,
        );
        await expectLater(
          repository.updateMyProfile(
            fullName: 'Ahmad',
            phone: '081234567890',
            gender: 'Lainnya',
          ),
          throwsArgumentError,
        );
      },
    );

    test('updateMyProfile membutuhkan sesi login', () async {
      final repository = _repository();
      await expectLater(
        repository.updateMyProfile(
          fullName: 'Ahmad Fauzi',
          phone: '081234567890',
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('Sesi autentikasi tidak ditemukan'),
          ),
        ),
      );
    });
  });
}
