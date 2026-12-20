import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile/auth/auth_controller.dart';
import 'package:mobile/data/repositories/safar_repository.dart';
import 'package:mobile/pages/role_shell.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _ago(Duration duration) =>
    DateTime.now().toUtc().subtract(duration).toIso8601String();

List<Map<String, dynamic>> _mixedNotifications() => [
  {
    'id': 'n1',
    'type': 'payment_verified',
    'title': 'Pembayaran Terverifikasi',
    'message': 'Pembayaran Anda sudah diverifikasi Travel.',
    'is_read': false,
    'created_at': _ago(const Duration(minutes: 5)),
  },
  {
    'id': 'n-admin',
    'type': 'admin_new_payment',
    'title': 'Pembayaran Baru Masuk',
    'message': 'Notifikasi operasional Travel.',
    'is_read': false,
    'created_at': _ago(const Duration(minutes: 10)),
  },
  {
    'id': 'n2',
    'type': 'document_submitted',
    'title': 'Dokumen Menunggu Verifikasi',
    'message': 'Berkas KTP Anda sedang ditinjau.',
    'is_read': false,
    'created_at': _ago(const Duration(hours: 2)),
  },
  {
    'id': 'n3',
    'type': 'due_h7',
    'title': 'Pengingat Cicilan',
    'message': 'Cicilan akan jatuh tempo dalam 7 hari.',
    'is_read': true,
    'created_at': _ago(const Duration(days: 3)),
  },
];

class _NotificationRepository extends SafarRepository {
  _NotificationRepository(
    super.client, {
    List<Map<String, dynamic>>? notifications,
  }) : notifications = (notifications ?? _mixedNotifications())
           .map((item) => Map<String, dynamic>.from(item))
           .toList();

  final List<Map<String, dynamic>> notifications;
  final List<String> readIds = [];
  int markAllCalls = 0;

  @override
  Future<Map<String, dynamic>> loadSection(
    String role,
    String section,
    String profileId,
  ) async {
    if (section == 'Notifikasi') {
      return {
        'summary': const {},
        'items': filterNotificationsForRole(role, notifications)
            .map((item) => Map<String, dynamic>.from(item))
            .toList(),
      };
    }
    return {'summary': const {}, 'items': const []};
  }

  @override
  Future<void> markNotificationRead(String notificationId) async {
    readIds.add(notificationId);
    final index = notifications.indexWhere(
      (item) => item['id'] == notificationId,
    );
    if (index >= 0) {
      notifications[index] = {...notifications[index], 'is_read': true};
    }
  }

  @override
  Future<void> markAllNotificationsRead() async {
    markAllCalls++;
    for (var index = 0; index < notifications.length; index++) {
      notifications[index] = {...notifications[index], 'is_read': true};
    }
  }
}

Future<void> _pumpRoleShell(
  WidgetTester tester,
  SafarRepository repository, {
  required Map<String, dynamic> profile,
}) async {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'test-publishable-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  final authController = AuthController(client);
  addTearDown(authController.dispose);

  await tester.pumpWidget(
    MaterialApp(
      home: RoleShell(
        authController: authController,
        repository: repository,
        profile: profile,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _usePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('filter notifikasi mengikuti peran portal web', () {
    final items = _mixedNotifications();

    expect(
      filterNotificationsForRole('jamaah', items).map((item) => item['id']),
      ['n1', 'n2', 'n3'],
    );
    expect(filterNotificationsForRole('travel', items), hasLength(4));
    expect(filterNotificationsForRole('platform_admin', items), hasLength(4));
    expect(unreadNotificationCountForRole('jamaah', items), 2);
    expect(unreadNotificationCountForRole('travel', items), 3);
  });

  testWidgets(
    'badge lonceng menghitung notifikasi jamaah dan semua dibaca memperbarui badge',
    (tester) async {
      _usePhoneViewport(tester);
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-publishable-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      final repository = _NotificationRepository(client);
      await _pumpRoleShell(
        tester,
        repository,
        profile: const {
          'id': 'test-profile',
          'full_name': 'Jamaah Uji Lokal',
          'role': 'jamaah',
        },
      );

      final appBarBadge = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('2'),
      );
      expect(appBarBadge, findsOneWidget);

      await tester.tap(find.byTooltip('Notifikasi'));
      await tester.pumpAndSettle();

      expect(find.text('Notifikasi'), findsOneWidget);
      expect(find.text('2 baru'), findsOneWidget);
      expect(find.text('Semua dibaca'), findsOneWidget);
      expect(find.text('Pembayaran Terverifikasi'), findsOneWidget);
      expect(find.text('Dokumen Menunggu Verifikasi'), findsOneWidget);
      expect(find.text('Pembayaran Baru Masuk'), findsNothing);
      expect(find.textContaining('mnt lalu'), findsOneWidget);
      expect(find.textContaining('hari lalu'), findsOneWidget);

      await tester.tap(find.text('Pembayaran Terverifikasi'));
      await tester.pumpAndSettle();
      expect(repository.readIds, ['n1']);
      expect(find.text('1 baru'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('1')),
        findsOneWidget,
      );

      await tester.tap(find.text('Semua dibaca'));
      await tester.pumpAndSettle();
      expect(repository.markAllCalls, 1);
      expect(find.text('1 baru'), findsNothing);
      expect(find.text('Semua dibaca'), findsNothing);
      expect(find.text('Dibaca'), findsNWidgets(3));
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('1')),
        findsNothing,
      );
    },
  );

  testWidgets('halaman Notifikasi menampilkan empty state tanpa tombol mark-all', (
    tester,
  ) async {
    _usePhoneViewport(tester);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final repository = _NotificationRepository(client, notifications: const []);
    await _pumpRoleShell(
      tester,
      repository,
      profile: const {
        'id': 'test-profile',
        'full_name': 'Jamaah Uji Lokal',
        'role': 'jamaah',
      },
    );

    await tester.tap(find.byTooltip('Notifikasi'));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada notifikasi'), findsOneWidget);
    expect(find.text('Semua dibaca'), findsNothing);
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('0')),
      findsNothing,
    );
  });
}
