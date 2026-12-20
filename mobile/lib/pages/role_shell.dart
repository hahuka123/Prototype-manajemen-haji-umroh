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
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final AssistantSession _assistantSession = AssistantSession();
  int _selectedIndex = 0;
  int _unreadNotifications = 0;
  int _unreadRequest = 0;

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
    _Section('Paket', Icons.card_travel_outlined),
    _Section('Pengguna', Icons.people_outline),
    _Section('SAFAR AI', Icons.auto_awesome_outlined),
  ];

  /// Tab utama pada navigasi bawah. Menu lainnya tetap tersedia lewat drawer.
  static const _primaryTitles = <String, List<String>>{
    'jamaah': ['Beranda', 'Paket', 'Dokumen', 'Profil', 'SAFAR AI'],
    'travel': ['Beranda', 'Jamaah', 'Dokumen', 'Paket', 'Pembayaran'],
    'platform_admin': ['Beranda', 'Travel', 'Paket', 'Pengguna', 'SAFAR AI'],
  };

  List<_Section> get _sections => switch (widget.profile['role']) {
    'jamaah' => _jamaahSections,
    'travel' => _travelSections,
    'platform_admin' => _platformSections,
    _ => const [],
  };

  String get _role => widget.profile['role'] as String? ?? '';

  String get _roleLabel => switch (_role) {
    'jamaah' => 'Jamaah',
    'travel' => 'Travel',
    'platform_admin' => 'Admin Platform',
    _ => 'SAFAR',
  };

  String get _portalLabel => switch (_role) {
    'jamaah' => 'Portal Jamaah',
    'travel' => 'Portal Travel',
    'platform_admin' => 'Portal Platform Admin',
    _ => 'Portal SAFAR',
  };

  String get _fullName =>
      widget.profile['full_name'] as String? ?? 'Pengguna SAFAR';

  @override
  void initState() {
    super.initState();
    _refreshUnreadNotifications();
  }

  @override
  void didUpdateWidget(covariant RoleShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile['id'] != widget.profile['id'] ||
        oldWidget.profile['role'] != widget.profile['role']) {
      _unreadNotifications = 0;
      _refreshUnreadNotifications();
    }
  }

  /// Memuat jumlah notifikasi belum dibaca untuk badge lonceng AppBar.
  /// Kegagalan jaringan/RLS diabaikan agar navigasi tetap berjalan (badge 0).
  Future<void> _refreshUnreadNotifications() async {
    final profileId = widget.profile['id'];
    if (profileId is! String || profileId.isEmpty) {
      if (mounted && _unreadNotifications != 0) {
        setState(() => _unreadNotifications = 0);
      }
      return;
    }
    final role = _role;
    final request = ++_unreadRequest;
    try {
      final count = await widget.repository.unreadNotificationCount(
        role,
        profileId,
      );
      if (!mounted ||
          request != _unreadRequest ||
          profileId != widget.profile['id']) {
        return;
      }
      setState(() => _unreadNotifications = count);
    } catch (_) {
      if (!mounted ||
          request != _unreadRequest ||
          profileId != widget.profile['id']) {
        return;
      }
      setState(() => _unreadNotifications = 0);
    }
  }

  String get _initials => _initialsOf(_fullName);

  int get _profileIndex =>
      _sections.indexWhere((item) => item.title == 'Profil');

  int? get _notificationIndex {
    final index = _sections.indexWhere((item) => item.title == 'Notifikasi');
    return index < 0 ? null : index;
  }

  List<int> get _bottomIndices {
    final titles = _primaryTitles[_role] ?? const <String>[];
    final indices = <int>[];
    for (final title in titles) {
      final index = _sections.indexWhere((item) => item.title == title);
      if (index >= 0) indices.add(index);
    }
    if (indices.isEmpty) {
      for (var index = 0; index < _sections.length && index < 5; index++) {
        indices.add(index);
      }
    }
    return indices;
  }

  void _openDrawer() => _scaffoldKey.currentState?.openDrawer();

  void _selectSection(int index) {
    if (index == _selectedIndex) return;
    setState(() => _selectedIndex = index);
    _refreshUnreadNotifications();
  }

  Future<void> _signOut() async {
    try {
      await widget.authController.signOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengakhiri sesi: $error'),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    if (sections.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('Role tidak memiliki akses.')),
      );
    }

    final section = sections[_selectedIndex];
    final palette = AppTheme.paletteFor(_role);
    final baseTheme = Theme.of(context);
    final theme = baseTheme.copyWith(
      colorScheme: baseTheme.colorScheme.copyWith(primary: palette.accent),
    );

    return Theme(
      data: theme,
      child: Scaffold(
        key: _scaffoldKey,
        appBar: AppBar(
          leadingWidth: 54,
          leading: IconButton(
            tooltip: 'Buka menu navigasi',
            onPressed: _openDrawer,
            icon: const Icon(Icons.menu_rounded),
          ),
          title: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'SELAMAT DATANG',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: AppTheme.muted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _fullName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          shape: const Border(bottom: BorderSide(color: AppTheme.border)),
          actions: [
            if (_notificationIndex case final index?)
              IconButton(
                tooltip: 'Notifikasi',
                onPressed: () => _selectSection(index),
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(Icons.notifications_none_rounded, size: 22),
                    if (_unreadNotifications > 0)
                      Positioned(
                        right: -7,
                        top: -6,
                        child: Container(
                          constraints: const BoxConstraints(
                            minWidth: 18,
                            minHeight: 18,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: const Color(0xffdc2626),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x73dc2626),
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Text(
                            _unreadNotifications > 99
                                ? '99+'
                                : '$_unreadNotifications',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            PopupMenuButton<String>(
              tooltip: 'Menu akun',
              offset: const Offset(0, 46),
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              onSelected: (value) {
                if (value == 'profile' && _profileIndex >= 0) {
                  _selectSection(_profileIndex);
                } else if (value == 'logout') {
                  _signOut();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem<String>(
                  enabled: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _roleLabel,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                if (_profileIndex >= 0)
                  const PopupMenuItem<String>(
                    value: 'profile',
                    child: Row(
                      children: [
                        Icon(Icons.person_outline, size: 18),
                        SizedBox(width: 10),
                        Text('Profil saya'),
                      ],
                    ),
                  ),
                const PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(Icons.logout_rounded, size: 18),
                      SizedBox(width: 10),
                      Text('Keluar'),
                    ],
                  ),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: palette.accent,
                  child: Text(
                    _initials,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        drawer: _RoleDrawer(
          roleLabel: _roleLabel,
          portalLabel: _portalLabel,
          fullName: _fullName,
          initials: _initials,
          sections: sections,
          selectedIndex: _selectedIndex,
          palette: palette,
          onSelect: (index) {
            Navigator.of(context).pop();
            _selectSection(index);
          },
          onLogout: () {
            Navigator.of(context).pop();
            _signOut();
          },
        ),
        body: section.title == 'SAFAR AI'
            ? AssistantPage(
                key: ValueKey('$_role-SAFAR AI'),
                role: _role,
                profile: widget.profile,
                repository: widget.repository,
                session: _assistantSession,
              )
            : SectionPage(
                key: ValueKey('$_role-${section.title}'),
                role: _role,
                profile: widget.profile,
                section: section.title,
                repository: widget.repository,
                onProfileUpdated: () =>
                    widget.authController.retryProfile(),
                onNotificationsChanged: _refreshUnreadNotifications,
              ),
        bottomNavigationBar: _SafarBottomNav(
          sections: sections,
          indices: _bottomIndices,
          selectedIndex: _selectedIndex,
          palette: palette,
          onSelect: _selectSection,
        ),
      ),
    );
  }
}

class _SafarBottomNav extends StatelessWidget {
  const _SafarBottomNav({
    required this.sections,
    required this.indices,
    required this.selectedIndex,
    required this.palette,
    required this.onSelect,
  });

  final List<_Section> sections;
  final List<int> indices;
  final int selectedIndex;
  final RolePalette palette;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(
            children: [
              for (final index in indices)
                Expanded(
                  child: _BottomNavItem(
                    section: sections[index],
                    selected: index == selectedIndex,
                    palette: palette,
                    onTap: () => onSelect(index),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.section,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final _Section section;
  final bool selected;
  final RolePalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: section.title,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                width: 44,
                height: 27,
                decoration: BoxDecoration(
                  gradient: selected ? palette.gradient : null,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: palette.accent.withValues(alpha: 0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  section.icon,
                  size: 19,
                  color: selected ? Colors.white : AppTheme.muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                section.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9.5,
                  height: 1.1,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? palette.accent : AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleDrawer extends StatelessWidget {
  const _RoleDrawer({
    required this.roleLabel,
    required this.portalLabel,
    required this.fullName,
    required this.initials,
    required this.sections,
    required this.selectedIndex,
    required this.palette,
    required this.onSelect,
    required this.onLogout,
  });

  final String roleLabel;
  final String portalLabel;
  final String fullName;
  final String initials;
  final List<_Section> sections;
  final int selectedIndex;
  final RolePalette palette;
  final ValueChanged<int> onSelect;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final faded = Colors.white.withValues(alpha: 0.7);
    return Drawer(
      width: 300,
      backgroundColor: AppTheme.deep,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 10, 18),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: palette.gradient,
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: [
                        BoxShadow(
                          color: palette.accent.withValues(alpha: 0.4),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.mosque_outlined,
                      color: Colors.white,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SAFAR',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          portalLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: faded,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup menu',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: faded, size: 21),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Text(
                      'MENU ${roleLabel.toUpperCase()}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.4),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  for (var index = 0; index < sections.length; index++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _DrawerNavItem(
                        section: sections[index],
                        selected: index == selectedIndex,
                        palette: palette,
                        onTap: () => onSelect(index),
                      ),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: Colors.white.withValues(alpha: 0.12),
                        child: Text(
                          initials,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              roleLabel,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.5),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Keluar',
                        onPressed: onLogout,
                        icon: const Icon(
                          Icons.logout_rounded,
                          color: Colors.white70,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Prototipe v2.0 • Supabase RLS',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.35),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerNavItem extends StatelessWidget {
  const _DrawerNavItem({
    required this.section,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final _Section section;
  final bool selected;
  final RolePalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            gradient: selected ? palette.gradient : null,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: palette.accent.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Icon(
                section.icon,
                size: 19,
                color: selected
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.72),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  section.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.75),
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (selected)
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section {
  const _Section(this.title, this.icon);

  final String title;
  final IconData icon;
}

String _initialsOf(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) return 'S';
  if (words.length == 1) {
    return words.first.substring(0, 1).toUpperCase();
  }
  return '${words.first.substring(0, 1)}${words.last.substring(0, 1)}'
      .toUpperCase();
}
