import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

/// Mandatory post-Google-Sign-In step for setting Name + unique Username.
/// Backed by AppState.needsProfileCompletion across app closes / cache clears.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  late final TextEditingController _nameController;
  final TextEditingController _usernameController = TextEditingController();
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppState>();
    _nameController = TextEditingController(
      text: appState.pendingGoogleDisplayName,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });

    final appState = context.read<AppState>();
    final err = await appState.completeGoogleProfile(
      name: _nameController.text,
      username: _usernameController.text,
    );

    if (!mounted) return;
    if (err != null) {
      setState(() {
        _errorText = err;
        _submitting = false;
      });
      return;
    }

    Navigator.pushNamedAndRemoveUntil(
      context,
      appState.settings.cameraCalibrated ? '/' : '/camera-calibration',
      (_) => false,
    );
  }

  Future<void> _signOut() async {
    HapticFeedback.selectionClick();
    await context.read<AppState>().logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/auth', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: p.surface,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Icon(
                        Icons.verified_user_rounded,
                        size: 52,
                        color: p.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Lengkapi Profil',
                      textAlign: TextAlign.center,
                      style: textTheme.displaySmall?.copyWith(
                        fontSize: 30,
                        color: p.onSurface,
                      ),
                    ),
                    if (appState.pendingGoogleEmail.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        appState.pendingGoogleEmail,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: p.secondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    _ProfileField(
                      controller: _nameController,
                      hintText: 'Nama Lengkap',
                      textInputAction: TextInputAction.next,
                      prefixIcon: Icons.badge_outlined,
                    ),
                    const SizedBox(height: 12),
                    _ProfileField(
                      controller: _usernameController,
                      hintText: 'Username',
                      textInputAction: TextInputAction.done,
                      prefixIcon: Icons.alternate_email_rounded,
                      onSubmitted: (_) => _submit(),
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _errorText!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: p.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    IsyaraTactileButton(
                      label: _submitting ? 'Menyimpan...' : 'Simpan & Lanjutkan',
                      fullWidth: true,
                      onPressed: _submitting ? null : _submit,
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _submitting ? null : _signOut,
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(
                        'Keluar / Ganti Akun',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: p.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final TextInputAction textInputAction;
  final IconData prefixIcon;
  final ValueChanged<String>? onSubmitted;

  const _ProfileField({
    required this.controller,
    required this.hintText,
    required this.textInputAction,
    required this.prefixIcon,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return TextField(
      controller: controller,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      style: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: p.onSurface,
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(
          fontFamily: 'Nunito',
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: p.onSurfaceVariant,
        ),
        prefixIcon: Icon(prefixIcon, color: p.onSurfaceVariant),
        filled: true,
        fillColor: p.surfaceContainer,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.outline, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.secondary, width: 2.5),
        ),
      ),
    );
  }
}
