import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/tts_service.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class ModeMejaBicaraScreen extends StatefulWidget {
  const ModeMejaBicaraScreen({super.key});

  @override
  State<ModeMejaBicaraScreen> createState() => _ModeMejaBicaraScreenState();
}

class _ModeMejaBicaraScreenState extends State<ModeMejaBicaraScreen> {
  static const List<({String label, String message})> _listenerQuickChips = [
    (label: 'Sebentar', message: 'Mohon tunggu sebentar, ya.'),
    (label: 'Silakan Duduk', message: 'Silakan duduk terlebih dahulu.'),
    (label: 'Tunggu Antrian', message: 'Silakan tunggu nomor antrian Anda.'),
  ];

  static const List<({String label, String message, bool primary})>
      _deafQuickChips = [
    (
      label: 'Pelan',
      message: 'Mohon bicara lebih pelan.',
      primary: true,
    ),
    (
      label: 'Ulangi',
      message: 'Mohon ulangi sekali lagi.',
      primary: false,
    ),
    (
      label: 'Tulis Saja',
      message: 'Boleh tolong tuliskan saja?',
      primary: false,
    ),
  ];

  late TtsService _tts;
  String _deafMessage = 'Saya mau ambil antrian poli.';
  String _listenerCaption = 'Silakan tunggu nomor 14, ya.';
  bool _sessionWiped = false;
  bool _speakDeafMessages = true;

  @override
  void initState() {
    super.initState();
    try {
      _tts = context.read<TtsService>();
    } catch (_) {
      _tts = TtsService();
    }
  }

  void _sendDeafQuick(String text) {
    HapticFeedback.lightImpact();
    setState(() {
      _deafMessage = text;
      _sessionWiped = false;
    });
    if (_speakDeafMessages) {
      _tts.speak(text);
    }
  }

  void _sendListenerQuick(String text) {
    HapticFeedback.lightImpact();
    setState(() {
      _listenerCaption = text;
      _sessionWiped = false;
    });
  }

  Future<void> _openReplySheet() async {
    final p = IsyaraPalette.of(context);
    final controller = TextEditingController();
    const presets = [
      'Nomor antrian Anda sudah dipanggil.',
      'Bisa tunjukkan kartu identitasnya?',
      'Loket berada di sebelah kanan.',
    ];

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        final bottomInset = MediaQuery.viewInsetsOf(sheetCtx).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Balas untuk Teman Tuli',
                  style: TextStyle(
                    fontFamily: 'Fredoka',
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: p.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Teks langsung tampil besar di sisi bawah tanpa disimpan ke disk.',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  maxLines: 2,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: p.onSurface,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Ketik balasan petugas...',
                    filled: true,
                    fillColor: p.surfaceContainer,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: p.outline, width: 2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: p.secondary, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: presets.map((preset) {
                    return _TactilePillChip(
                      label: preset,
                      onTap: () => Navigator.pop(sheetCtx, preset),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                IsyaraTactileButton(
                  label: 'Tampilkan di Caption',
                  icon: Icons.send_rounded,
                  fullWidth: true,
                  backgroundColor: p.secondary,
                  shadowColor: p.secondaryShadow,
                  textColor: p.onSecondary,
                  onPressed: () {
                    final text = controller.text.trim();
                    if (text.isNotEmpty) {
                      Navigator.pop(sheetCtx, text);
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );

    controller.dispose();
    if (result != null && result.trim().isNotEmpty && mounted) {
      _sendListenerQuick(result.trim());
    }
  }

  void _wipeSession() {
    HapticFeedback.heavyImpact();
    _tts.stop();
    setState(() {
      _deafMessage = '';
      _listenerCaption = '';
      _sessionWiped = true;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Sesi dihapus. Riwayat percakapan bersih dari memori.'),
        ),
      );
  }

  void _closeScreen() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacementNamed(context, '/jembatan');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // Top Half: Rotated 180deg for Opposite Listener
              Expanded(
                child: RotatedBox(
                  quarterTurns: 2,
                  child: Semantics(
                    container: true,
                    label: 'Sisi Lawan Bicara',
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: p.surfaceContainer,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: p.outline, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: p.outline,
                            offset: const Offset(0, 4),
                            blurRadius: 0,
                          ),
                        ],
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'PESAN TEMAN TULI',
                                  style: TextStyle(
                                    fontFamily: 'Nunito',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    color: p.secondary,
                                  ),
                                ),
                                _HeaderReplyButton(onPressed: _openReplySheet),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _deafMessage.isEmpty
                                  ? (_sessionWiped
                                      ? 'Sesi dihapus.'
                                      : 'Menunggu pesan Teman Tuli...')
                                  : '"$_deafMessage"',
                              style: TextStyle(
                                fontFamily: 'Fredoka',
                                fontSize: 28,
                                height: 1.2,
                                fontWeight: FontWeight.w700,
                                color: _deafMessage.isEmpty
                                    ? p.onSurfaceVariant
                                    : p.onSurface,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _listenerQuickChips.map((chip) {
                                return _TactilePillChip(
                                  label: chip.label,
                                  onTap: () => _sendListenerQuick(chip.message),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Center Privacy Control Bar
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    IsyaraIconButton(
                      icon: Icons.close_rounded,
                      semanticLabel: 'Tutup Meja Bicara',
                      onPressed: _closeScreen,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _WipeSessionButton(onPressed: _wipeSession),
                    ),
                  ],
                ),
              ),

              // Bottom Half: Facing Deaf User
              Expanded(
                child: Semantics(
                  container: true,
                  label: 'Sisi Anda',
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: p.primary, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: p.primaryShadow,
                          offset: const Offset(0, 4),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'LIVE CAPTION PETUGAS',
                                style: TextStyle(
                                  fontFamily: 'Nunito',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                  color: p.primary,
                                ),
                              ),
                              Wrap(
                                spacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _VoiceToggleIconButton(
                                    enabled: _speakDeafMessages,
                                    onTap: () => setState(
                                      () => _speakDeafMessages =
                                          !_speakDeafMessages,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.primaryContainer,
                                      borderRadius: BorderRadius.circular(999),
                                      border: p.isHighContrast
                                          ? Border.all(
                                              color: p.primaryBright,
                                              width: 1.5,
                                            )
                                          : null,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.hearing_rounded,
                                          size: 16,
                                          color: p.onPrimaryContainer,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Aktif',
                                          style: TextStyle(
                                            fontFamily: 'Nunito',
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: p.onPrimaryContainer,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _listenerCaption.isEmpty
                                ? (_sessionWiped
                                    ? 'Riwayat percakapan bersih.'
                                    : 'Menunggu balasan lawan bicara...')
                                : '"$_listenerCaption"',
                            style: TextStyle(
                              fontFamily: 'Fredoka',
                              fontSize: 28,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: _listenerCaption.isEmpty
                                  ? p.onSurfaceVariant
                                  : p.onSurface,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _deafQuickChips.map((chip) {
                              return _TactilePillChip(
                                label: chip.label,
                                isPrimary: chip.primary,
                                onTap: () => _sendDeafQuick(chip.message),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderReplyButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _HeaderReplyButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      label: 'Bicara atau ketik balasan untuk membalas',
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: p.secondary,
            borderRadius: BorderRadius.circular(14),
            border: p.isHighContrast
                ? Border.all(color: p.outline, width: 2)
                : null,
            boxShadow: [
              BoxShadow(
                color: p.secondaryShadow,
                offset: const Offset(0, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.mic_rounded, size: 18, color: p.onSecondary),
              const SizedBox(width: 6),
              Text(
                'Ketik Balasan',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: p.onSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WipeSessionButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _WipeSessionButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      label: 'Akhiri dan Hapus Sesi',
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: p.errorContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.error, width: 2),
            boxShadow: [
              BoxShadow(
                color: p.errorShadow,
                offset: const Offset(0, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.delete_sweep_rounded,
                  size: 20, color: p.onErrorContainer),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Akhiri & Hapus Sesi',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: p.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TactilePillChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool isPrimary;

  const _TactilePillChip({
    required this.label,
    required this.onTap,
    this.isPrimary = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final bg = isPrimary ? p.primaryBright : p.surface;
    final fg = isPrimary ? p.onPrimaryBright : p.onSurface;
    final border = isPrimary ? p.primaryShadow : p.outline;

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border, width: 2),
            boxShadow: [
              BoxShadow(
                color: border,
                offset: const Offset(0, 3),
                blurRadius: 0,
              ),
            ],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}

class _VoiceToggleIconButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;

  const _VoiceToggleIconButton({
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      toggled: enabled,
      label: enabled ? 'Suara otomatis aktif' : 'Suara otomatis nonaktif',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: enabled ? p.secondary.withValues(alpha: 0.14) : p.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: enabled ? p.secondary : p.outline,
              width: 1.5,
            ),
          ),
          child: Icon(
            enabled ? Icons.volume_up_rounded : Icons.volume_off_rounded,
            size: 20,
            color: enabled ? p.secondary : p.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
