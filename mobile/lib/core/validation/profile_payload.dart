/// Payload pembaruan profil yang sudah disaring memakai allowlist yang sama
/// dengan `sanitizeProfilePayload` pada web.
class ProfilePayload {
  const ProfilePayload({required this.profileData, required this.jamaahData});

  final Map<String, dynamic> profileData;
  final Map<String, dynamic> jamaahData;
}

const _sensitiveProfileKeys = [
  'role',
  'status',
  'package_id',
  'paket_id',
  'profile_id',
  'id',
  'nik',
];

String _text(dynamic value) => value == null ? '' : '$value';

ProfilePayload sanitizeProfilePayload(Map<String, dynamic> input) {
  final profileData = <String, dynamic>{};
  final jamaahData = <String, dynamic>{};

  final fullName = _text(input['nama_lengkap'] ?? input['full_name']).trim();
  if (fullName.isNotEmpty) {
    profileData['full_name'] = fullName;
  }

  final phone = _text(input['no_telepon'] ?? input['phone']).trim();
  if (phone.isNotEmpty) {
    profileData['phone'] = phone;
    jamaahData['phone'] = phone;
  }

  if (input.containsKey('alamat') || input.containsKey('address')) {
    jamaahData['address'] = _text(input['alamat'] ?? input['address']).trim();
  }

  if (input.containsKey('nomor_paspor') ||
      input.containsKey('passport_number')) {
    final passport = _text(input['nomor_paspor'] ?? input['passport_number'])
        .trim();
    jamaahData['passport_number'] = passport.isEmpty ? null : passport;
  }

  final gender = input['jenis_kelamin'] ?? input['gender'];
  if (gender == 'Laki-laki' || gender == 'Perempuan') {
    jamaahData['gender'] = gender;
  }

  final birthDate = _text(input['tanggal_lahir'] ?? input['birth_date']).trim();
  if (birthDate.isNotEmpty) {
    jamaahData['birth_date'] = birthDate;
  }

  for (final key in _sensitiveProfileKeys) {
    profileData.remove(key);
    jamaahData.remove(key);
  }

  return ProfilePayload(profileData: profileData, jamaahData: jamaahData);
}
