import 'input_validation.dart';

const bookingTravelerKeys = [
  'full_name',
  'nik',
  'passport_number',
  'birth_date',
  'gender',
  'phone',
  'address',
  'relationship',
  'is_primary',
];

String _text(dynamic value) => value == null ? '' : '$value';

String? _optionalText(dynamic value) {
  final text = _text(value).trim();
  return text.isEmpty ? null : text;
}

bool _asBool(dynamic value) {
  if (value is bool) return value;
  final text = _text(value).toLowerCase();
  return text == 'true' || text == 't' || text == '1';
}

/// Menyaring data jamaah menjadi array `travelers` yang hanya berisi field
/// yang dibaca RPC `create_booking_request`, sekaligus memvalidasi aturan
/// yang sama sebelum dikirim ke server.
List<Map<String, dynamic>> sanitizeBookingTravelers(
  List<Map<String, dynamic>> input, {
  DateTime? today,
}) {
  if (input.isEmpty) {
    throw ArgumentError('Booking request minimal berisi 1 jamaah.');
  }
  if (input.length > 50) {
    throw ArgumentError('Booking request maksimal berisi 50 jamaah.');
  }

  final result = <Map<String, dynamic>>[];
  final seenNik = <String>{};
  var primaryCount = 0;

  for (var index = 0; index < input.length; index++) {
    final number = index + 1;
    final raw = input[index];

    final fullName = _text(raw['full_name']).trim();
    if (fullName.isEmpty) {
      throw ArgumentError('Nama jamaah ke-$number wajib diisi.');
    }

    final nik = _text(raw['nik']).trim();
    if (InputValidation.nik(nik) != null) {
      throw ArgumentError('NIK jamaah ke-$number harus 16 digit angka.');
    }
    if (!seenNik.add(nik)) {
      throw ArgumentError('NIK jamaah tidak boleh duplikat dalam satu order.');
    }

    final birthDate = _text(raw['birth_date']).trim();
    if (birthDate.isEmpty) {
      throw ArgumentError('Tanggal lahir jamaah ke-$number wajib diisi.');
    }
    final birthError = InputValidation.birthDate(
      birthDate,
      required: true,
      mustBeBeforeToday: true,
      today: today,
    );
    if (birthError == 'Tanggal lahir harus sebelum hari ini.') {
      throw ArgumentError(
        'Tanggal lahir jamaah ke-$number harus sebelum hari ini.',
      );
    }
    if (birthError != null) {
      throw ArgumentError(
        'Tanggal lahir jamaah ke-$number tidak valid (format YYYY-MM-DD).',
      );
    }

    final gender = _text(raw['gender']).trim();
    if (InputValidation.gender(gender) != null) {
      throw ArgumentError(
        'Jenis kelamin jamaah ke-$number harus Laki-laki atau Perempuan.',
      );
    }

    final phone = _optionalText(raw['phone']);
    if (phone != null && InputValidation.phoneNumber(phone) != null) {
      throw ArgumentError('Nomor telepon jamaah ke-$number tidak valid.');
    }

    final isPrimary = _asBool(raw['is_primary']);
    if (isPrimary) {
      primaryCount++;
      if (primaryCount > 1) {
        throw ArgumentError('Hanya satu jamaah utama yang boleh ditandai.');
      }
    }

    result.add({
      'full_name': fullName,
      'nik': nik,
      'passport_number': _optionalText(raw['passport_number']),
      'birth_date': birthDate,
      'gender': gender,
      'phone': phone,
      'address': _optionalText(raw['address']),
      'relationship': _optionalText(raw['relationship']),
      'is_primary': isPrimary,
    });
  }

  return result;
}
