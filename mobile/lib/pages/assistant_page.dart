import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../data/repositories/assistant_repository.dart';
import '../data/repositories/safar_repository.dart';

class AssistantPage extends StatefulWidget {
  const AssistantPage({
    required this.role,
    required this.profile,
    required this.repository,
    required this.session,
    super.key,
  });

  final String role;
  final Map<String, dynamic> profile;
  final SafarRepository repository;
  final AssistantSession session;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

/// Menyimpan percakapan selama aplikasi berjalan agar pesan tidak hilang saat
/// pengguna berpindah tab. Riwayat tetap tidak disimpan ke perangkat/server.
class AssistantSession {
  final List<AssistantMessage> messages = [];
  bool seeded = false;
}

class _AssistantPageState extends State<AssistantPage> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  List<AssistantMessage> get _messages => widget.session.messages;
  bool _busy = false;

  _AssistantRoleContent get _content => _contentForRole(widget.role);

  @override
  void initState() {
    super.initState();
    if (!widget.session.seeded) {
      widget.session.seeded = true;
      _seedGreeting();
    }
    _scrollToBottom();
  }

  void _seedGreeting() {
    _messages.add(
      AssistantMessage.assistant(
        '${_content.greeting}\n\nSaya hanya membaca ringkasan akun Anda dan '
        'tidak dapat mengubah data, memverifikasi pembayaran, atau menyetujui izin.',
      ),
    );
  }

  void _resetConversation() {
    if (_busy) return;
    setState(() {
      _messages
        ..clear()
        ..add(
          AssistantMessage.assistant(
            '${_content.greeting}\n\nSaya hanya membaca ringkasan akun Anda dan '
            'tidak dapat mengubah data, memverifikasi pembayaran, atau menyetujui izin.',
          ),
        );
    });
    _controller.clear();
  }

  List<String> get _remainingSuggestions {
    final asked = _messages
        .where((message) => message.sender == AssistantSender.user)
        .map((message) => message.text.trim())
        .toSet();
    return _content.suggestions
        .where((suggestion) => !asked.contains(suggestion))
        .toList();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final message = (preset ?? _controller.text).trim();
    if (message.isEmpty || _busy) return;
    HapticFeedback.lightImpact();

    setState(() {
      _busy = true;
      _messages.add(AssistantMessage.user(message));
    });
    _controller.clear();
    _scrollToBottom();

    try {
      final reply = await widget.repository.askAssistant(message);
      if (!mounted) return;
      setState(() {
        _messages.add(
          AssistantMessage.assistant(
            reply.reply,
            mode: reply.mode,
          ),
        );
      });
    } on AssistantException catch (error) {
      if (!mounted) return;
      setState(() {
        _messages.add(AssistantMessage.error(error.message));
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          AssistantMessage.error(
            'SAFAR AI belum dapat dihubungi. Periksa koneksi Anda lalu coba lagi.',
          ),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final suggestions = _remainingSuggestions;
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xff064e3b), Color(0xff0f766e)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'SAFAR AI',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        letterSpacing: 0.3,
                      ),
                    ),
                    Text(
                      'Asisten ${_content.label} · read-only',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      color: Colors.white,
                      size: 13,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Aman',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (_messages.length > 1)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Tooltip(
                    message: 'Mulai ulang percakapan',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: _busy ? null : _resetConversation,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                        ),
                        child: const Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                          size: 17,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            itemCount: _messages.length + (_busy ? 1 : 0),
            itemBuilder: (context, index) {
              if (index >= _messages.length) {
                return const _TypingBubble();
              }
              return _MessageBubble(message: _messages[index]);
            },
          ),
        ),
        if (!_busy && suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 0, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 16, bottom: 6),
                  child: Text(
                    'Saran pertanyaan',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: AppTheme.muted,
                    ),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(right: 16),
                  child: Row(
                    children: [
                      for (final suggestion in suggestions) ...[
                        ActionChip(
                          avatar: Icon(
                            Icons.auto_awesome_outlined,
                            size: 14,
                            color: accent,
                          ),
                          label: Text(
                            suggestion,
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () => _send(suggestion),
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: AppTheme.border),
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          enabled: !_busy,
                          minLines: 1,
                          maxLines: 3,
                          maxLength: assistantMaxMessageLength,
                          textInputAction: TextInputAction.newline,
                          decoration: const InputDecoration(
                            hintText: 'Tulis pertanyaan tentang akun SAFAR…',
                            counterText: '',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: FilledButton(
                          onPressed: _busy ? null : () => _send(),
                          style: FilledButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: accent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded, size: 19),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    assistantDisclaimer,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.4,
                      color: AppTheme.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final AssistantMessage message;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: message.text));
    HapticFeedback.selectionClick();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Jawaban disalin ke papan klip.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final isUser = message.sender == AssistantSender.user;
    final bubbleColor = message.isError
        ? const Color(0xfffef2f2)
        : isUser
            ? accent
            : Colors.white;
    final textColor = message.isError
        ? const Color(0xff991b1b)
        : isUser
            ? Colors.white
            : const Color(0xff1e293b);
    final showMeta = message.mode != null || (!isUser && !message.isError);

    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * (isUser ? 0.8 : 0.72),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 9),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 6),
            bottomRight: Radius.circular(isUser ? 6 : 16),
          ),
          border: isUser
              ? null
              : Border.all(
                  color: message.isError
                      ? const Color(0xfffecaca)
                      : AppTheme.border,
                ),
          boxShadow: isUser ? null : AppTheme.softShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message.text,
              style: TextStyle(
                color: textColor,
                fontSize: 13.5,
                height: 1.5,
              ),
            ),
            if (showMeta) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.mode != null)
                    Text(
                      message.mode == 'provider'
                          ? 'Model AI'
                          : 'Panduan lokal',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: AppTheme.muted,
                      ),
                    ),
                  if (!isUser && !message.isError) ...[
                    if (message.mode != null) const SizedBox(width: 8),
                    Tooltip(
                      message: 'Salin jawaban',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => _copy(context),
                        child: const Padding(
                          padding: EdgeInsets.all(3),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.copy_rounded,
                                size: 12,
                                color: AppTheme.muted,
                              ),
                              SizedBox(width: 3),
                              Text(
                                'Salin',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );

    if (isUser) {
      return Align(alignment: Alignment.centerRight, child: bubble);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          margin: const EdgeInsets.only(right: 8, top: 2),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(Icons.auto_awesome, size: 14, color: accent),
        ),
        Flexible(
          child: Align(alignment: Alignment.centerLeft, child: bubble),
        ),
      ],
    );
  }
}

class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _opacity(int index) {
    final t = (_controller.value + index / 3) % 1;
    final wave = 1 - (2 * (t - 0.5)).abs();
    return 0.3 + 0.7 * wave;
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          margin: const EdgeInsets.only(right: 8, top: 2),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(Icons.auto_awesome, size: 14, color: accent),
        ),
        Flexible(
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(6),
                bottomRight: Radius.circular(16),
              ),
              border: Border.all(color: AppTheme.border),
              boxShadow: AppTheme.softShadow,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var index = 0; index < 3; index++)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Opacity(
                            opacity: _opacity(index),
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Flexible(
                  child: Text(
                    'SAFAR AI sedang menyiapkan jawaban…',
                    style: TextStyle(fontSize: 12, color: AppTheme.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

enum AssistantSender { user, assistant }

class AssistantMessage {
  const AssistantMessage._({
    required this.sender,
    required this.text,
    this.mode,
    this.isError = false,
  });

  factory AssistantMessage.user(String text) =>
      AssistantMessage._(sender: AssistantSender.user, text: text);

  factory AssistantMessage.assistant(String text, {String? mode}) =>
      AssistantMessage._(
        sender: AssistantSender.assistant,
        text: text,
        mode: mode,
      );

  factory AssistantMessage.error(String text) => AssistantMessage._(
        sender: AssistantSender.assistant,
        text: text,
        isError: true,
      );

  final AssistantSender sender;
  final String text;
  final String? mode;
  final bool isError;
}

class _AssistantRoleContent {
  const _AssistantRoleContent({
    required this.label,
    required this.greeting,
    required this.suggestions,
  });

  final String label;
  final String greeting;
  final List<String> suggestions;
}

_AssistantRoleContent _contentForRole(String role) {
  switch (role) {
    case 'travel':
      return const _AssistantRoleContent(
        label: 'Travel',
        greeting:
            'Saya SAFAR AI. Saya dapat merangkum izin PPIU/PIHK, paket, dokumen, '
            'dan pembayaran Travel Anda.',
        suggestions: [
          'Ringkas kondisi operasional Travel saya.',
          'Apakah izin PPIU dan PIHK saya masih berlaku?',
          'Pembayaran mana yang menunggu verifikasi?',
        ],
      );
    case 'platform_admin':
      return const _AssistantRoleContent(
        label: 'Platform Admin',
        greeting:
            'Saya SAFAR AI. Saya dapat merangkum agregat Travel, pengguna, paket, '
            'order, dan antrean izin platform.',
        suggestions: [
          'Ringkas kondisi platform SAFAR.',
          'Berapa izin yang masih menunggu verifikasi?',
          'Bagaimana distribusi akun per role?',
        ],
      );
    case 'jamaah':
    default:
      return const _AssistantRoleContent(
        label: 'Jamaah',
        greeting:
            'Assalamu’alaikum. Saya SAFAR AI. Saya dapat membantu menjelaskan '
            'status pesanan, tagihan, dokumen, paket, dan jadwal perjalanan Anda.',
        suggestions: [
          'Bagaimana status pesanan saya?',
          'Dokumen apa yang masih perlu saya lengkapi?',
          'Kapan jadwal keberangkatan paket saya?',
        ],
      );
  }
}
