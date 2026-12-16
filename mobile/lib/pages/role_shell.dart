import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../core/theme/app_theme.dart';
import '../data/repositories/safar_repository.dart';
import 'assistant_page.dart';
import 'section_page.dart';

class RoleShell extends StatefulWidget {
  const RoleShell({
    required this.authController,
    required this.repository,
    required this.profile,
    super.key,
  });

  final AuthController authController;
  final SafarRepository repository;
  final Map<String, dynamic> profile;

  @override
  State<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends State<RoleShell> {
  int _selectedIndex = 0;
  final AssistantSession _assistantSession = AssistantSession();

  static const _jamaahSections = [
    _Section('Beranda', Icons.home_outlined),
    _Section('Profil', Icons.person_outline),
    _Section('Paket', Icons.flight_outlined),
    _Section('Dokumen', Icons.folder_outlined),
    _Section('Tagihan', Icons.receipt_long_outlined),
    _Section('Jadwal', Icons.event_note_outlined),
    _Section('Notifikasi', Icons.notifications_none),
    _Section('SAFAR AI', Icons.auto_awesome_outlined),
  ];
  static const _travelSections = [
    _Section('Beranda', Icons.home_outlined),
    _Section('Jamaah', Icons.groups_outlined),
    _Section('Paket', Icons.card_travel_outlined),
    _Section('Dokumen', Icons.folder_outlined),
    _Section('Pembayaran', Icons.payments_outlined),
    _Section('Jadwal', Icons.event_note_outlined),
    _Section('Notifikasi', Icons.notifications_none),
    _Section('SAFAR AI', Icons.auto_awesome_outlined),
  ];
  static const _platformSections = [
    _Section('Beranda', Icons.home_outlined),
    _Section('Travel', Icons.apartment_outlined),
    _Section('Pengguna', Icons.people_outline),
    _Section('SAFAR AI', Icons.auto_awesome_outlined),
  ];

  List<_Section> get _sections => switch (widget.profile['role']) {
    'jamaah' => _jamaahSections,
    'travel' => _travelSections,
    'platform_admin' => _platformSections,
    _ => const [],
  };

  String get _roleLabel => switch (widget.profile['role']) {
    'jamaah' => 'Jamaah',
    'travel' => 'Travel',
    'platform_admin' => 'Admin Platform',
    _ => 'SAFAR',
  };

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    if (sections.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('Role tidak memiliki akses.')),
      );
    }
    final section = sections[_selectedIndex];
    final fullName = widget.profile['full_name'] as String? ?? 'Pengguna SAFAR';

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'SAFAR',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.5),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Menu akun',
            icon: const Icon(Icons.account_circle_outlined),
            onSelected: (value) async {
              if (value == 'logout') {
                try {
                  await widget.authController.signOut();
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Gagal mengakhiri sesi: $error')),
                    );
                  }
                }
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fullName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(_roleLabel, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'logout', child: Text('Keluar')),
            ],
          ),
        ],
      ),
      body: section.title == 'SAFAR AI'
          ? AssistantPage(
              key: ValueKey('${widget.profile['role']}-SAFAR AI'),
              role: widget.profile['role'] as String,
              profile: widget.profile,
              repository: widget.repository,
              session: _assistantSession,
            )
          : SectionPage(
              key: ValueKey('${widget.profile['role']}-${section.title}'),
              role: widget.profile['role'] as String,
              profile: widget.profile,
              section: section.title,
              repository: widget.repository,
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: sections
            .map(
              (item) => NavigationDestination(
                icon: Icon(item.icon),
                label: item.title,
              ),
            )
            .toList(),
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        indicatorColor: AppTheme.green.withValues(alpha: 0.12),
      ),
    );
  }
}

class _Section {
  const _Section(this.title, this.icon);

  final String title;
  final IconData icon;
}
