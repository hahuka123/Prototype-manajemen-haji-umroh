import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/data/repositories/safar_repository.dart';
import 'package:mobile/pages/section_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _StageRepository extends SafarRepository {
  _StageRepository(super.client, {this.fail = false});

  bool fail;

  @override
  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async {
    if (fail) throw StateError('Koneksi terputus.');
    switch (section) {
      case 'Travel':
        return {
          'summary': const {},
          'items': [
            {
              'id': 't1',
              'name': 'Travel Satu',
              'address': 'Alamat Satu',
              'phone': '0800000001',
              'verification_status': 'verified',
            },
            {
              'id': 't2',
              'name': 'Travel Dua',
              'address': 'Alamat Dua',
              'phone': '0800000002',
              'verification_status': 'pending',
            },
            {
              'id': 't3',
              'name': 'Travel Tiga',
              'address': 'Alamat Tiga',
              'phone': '0800000003',
              'verification_status': 'rejected',
            },
            {
              'id': 't4',
              'name': 'Travel Empat',
              'address': 'Alamat Empat',
              'phone': '0800000004',
              'verification_status': 'suspended',
            },
            {
              'id': 't5',
              'name': 'Travel Lima',
              'address': 'Alamat Lima',
              'phone': '0800000005',
              'verification_status': 'draft',
            },
          ],
        };
      case 'Pembayaran':
        return {
          'summary': const {},
          'items': [
            {
              'id': 'pay1',
              'amount': 1000000,
              'payment_method': 'transfer',
              'payment_date': '2026-12-01',
              'status': 'pending',
              'jamaah': {
                'profiles': {'full_name': 'Jamaah Satu'},
              },
            },
            {
              'id': 'pay2',
              'amount': 2000000,
              'payment_method': 'transfer',
              'payment_date': '2026-12-02',
              'status': 'verified',
              'jamaah': {
                'profiles': {'full_name': 'Jamaah Dua'},
              },
            },
            {
              'id': 'pay3',
              'amount': 3000000,
              'payment_method': 'transfer',
              'payment_date': '2026-12-03',
              'status': 'rejected',
              'jamaah': {
                'profiles': {'full_name': 'Jamaah Tiga'},
              },
            },
          ],
          'terms': const [],
        };
      case 'Paket':
        return {
          'summary': const {},
          'items': const [],
          'own_package': const {},
          'orders': [
            {
              'id': 'o1',
              'order_number': 'ORD-1',
              'status': 'requested',
              'traveler_count': 1,
              'total_amount': 1000000,
              'packages': {'name': 'Paket Satu'},
            },
            {
              'id': 'o2',
              'order_number': 'ORD-2',
              'status': 'awaiting_payment',
              'traveler_count': 1,
              'total_amount': 2000000,
              'packages': {'name': 'Paket Dua'},
            },
            {
              'id': 'o3',
              'order_number': 'ORD-3',
              'status': 'payment_submitted',
              'traveler_count': 1,
              'total_amount': 3000000,
              'packages': {'name': 'Paket Tiga'},
            },
            {
              'id': 'o4',
              'order_number': 'ORD-4',
              'status': 'confirmed',
              'traveler_count': 1,
              'total_amount': 4000000,
              'packages': {'name': 'Paket Empat'},
            },
          ],
          'notice': null,
        };
      default:
        return {'summary': const {}, 'items': const []};
    }
  }
}

Future<void> _pumpSection(
  WidgetTester tester, {
  required String role,
  required String section,
  required SafarRepository repository,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SectionPage(
          key: ValueKey('$role-$section'),
          role: role,
          profile: {
            'id': 'test-profile',
            'full_name': 'Pengguna Uji',
            'role': role,
          },
          section: section,
          repository: repository,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('status badge memakai label dan palet web SAFAR', (tester) async {
    _useTallViewport(tester);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repository = _StageRepository(client);

    await _pumpSection(
      tester,
      role: 'platform_admin',
      section: 'Travel',
      repository: repository,
    );

    expect(find.text('Manajemen Travel'), findsOneWidget);
    expect(find.text('Terverifikasi'), findsOneWidget);
    expect(find.text('Menunggu Verifikasi'), findsOneWidget);
    expect(find.text('Ditolak'), findsOneWidget);
    expect(find.text('Ditangguhkan'), findsOneWidget);
    expect(find.text('Draft'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('Terverifikasi')).style?.color,
      AppTheme.statusVerifiedText,
    );
    expect(
      tester.widget<Text>(find.text('Menunggu Verifikasi')).style?.color,
      AppTheme.statusPendingText,
    );
    expect(
      tester.widget<Text>(find.text('Ditolak')).style?.color,
      AppTheme.statusRejectedText,
    );
    expect(
      tester.widget<Text>(find.text('Draft')).style?.color,
      AppTheme.statusNeutralText,
    );

    await _pumpSection(
      tester,
      role: 'travel',
      section: 'Pembayaran',
      repository: repository,
    );
    expect(find.text('Verifikasi Pembayaran Transfer Bank'), findsOneWidget);
    expect(find.text('Menunggu Verifikasi'), findsOneWidget);
    expect(find.text('Terverifikasi'), findsOneWidget);
    expect(find.text('Ditolak'), findsOneWidget);

    await _pumpSection(
      tester,
      role: 'jamaah',
      section: 'Paket',
      repository: repository,
    );
    expect(find.text('Menunggu respons Travel'), findsOneWidget);
    expect(find.text('Menunggu pembayaran'), findsOneWidget);
    expect(find.text('Bukti pembayaran ditinjau'), findsOneWidget);
    expect(find.text('Terkonfirmasi'), findsOneWidget);
  });

  testWidgets('error state menampilkan pesan ramah dan tombol Coba lagi', (
    tester,
  ) async {
    _useTallViewport(tester);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repository = _StageRepository(client, fail: true);

    await _pumpSection(
      tester,
      role: 'jamaah',
      section: 'Paket',
      repository: repository,
    );

    expect(find.text('Data belum dapat dimuat'), findsOneWidget);
    expect(find.text('Koneksi terputus.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);

    repository.fail = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(find.text('Data belum dapat dimuat'), findsNothing);
    expect(find.text('Paket Perjalanan'), findsOneWidget);
    expect(find.text('Belum ada paket terpilih'), findsOneWidget);
    expect(find.text('Belum ada paket yang tayang saat ini.'), findsOneWidget);
  });
}
