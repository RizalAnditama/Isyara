import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class AuthScreen extends StatefulWidget {
  final bool upgradeFromGuest;

  const AuthScreen({super.key, this.upgradeFromGuest = false});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  late bool _isLogin;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppState>();
    _isLogin =
        widget.upgradeFromGuest ? false : appState.hasAnyRegisteredAccount;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _switchMode(bool isLogin) {
    if (_isLogin == isLogin) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isLogin = isLogin;
      _errorText = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });

    final appState = context.read<AppState>();
    String? error;
    if (_isLogin) {
      error = await appState.login(
        identifier: _usernameController.text,
        password: _passwordController.text,
      );
    } else {
      error = await appState.register(
        name: _nameController.text,
        username: _usernameController.text,
        email: _emailController.text,
        password: _passwordController.text,
      );
    }

    if (!mounted) return;
    if (error != null) {
      setState(() {
        _errorText = error;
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

  Future<void> _signInGoogle() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    final appState = context.read<AppState>();
    final outcome = await appState.signInWithGoogle();
    if (!mounted) return;

    switch (outcome) {
      case GoogleSignInOutcome.completed:
        Navigator.pushNamedAndRemoveUntil(
          context,
          appState.settings.cameraCalibrated ? '/' : '/camera-calibration',
          (_) => false,
        );
        break;
      case GoogleSignInOutcome.needsProfile:
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/complete-profile',
          (_) => false,
        );
        break;
      case GoogleSignInOutcome.cancelled:
        setState(() => _submitting = false);
        break;
      case GoogleSignInOutcome.failed:
        setState(() {
          _errorText =
              appState.lastAuthError ?? 'Gagal masuk dengan Google.';
          _submitting = false;
        });
        break;
    }
  }

  Future<void> _continueOfflineGuest() async {
    if (_submitting) return;
    HapticFeedback.selectionClick();
    final appState = context.read<AppState>();
    await appState.continueAsGuest();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(
      context,
      appState.settings.cameraCalibrated ? '/' : '/camera-calibration',
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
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
                      Icons.sign_language_rounded,
                      size: 52,
                      color: p.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Isyara',
                    textAlign: TextAlign.center,
                    style: textTheme.displaySmall?.copyWith(
                      fontSize: 34,
                      color: p.primary,
                    ),
                  ),
                  const SizedBox(height: 28),
                  _AuthModeSwitcher(
                    isLogin: _isLogin,
                    onChanged: _switchMode,
                  ),
                  const SizedBox(height: 20),
                  if (!_isLogin) ...[
                    _StitchTextField(
                      controller: _nameController,
                      hintText: 'Nama',
                      textInputAction: TextInputAction.next,
                      prefixIcon: Icons.badge_outlined,
                    ),
                    const SizedBox(height: 12),
                  ],
                  _StitchTextField(
                    controller: _usernameController,
                    hintText: _isLogin ? 'Email atau Username' : 'Username',
                    textInputAction: TextInputAction.next,
                    prefixIcon: Icons.alternate_email_rounded,
                  ),
                  if (!_isLogin) ...[
                    const SizedBox(height: 12),
                    _StitchTextField(
                      controller: _emailController,
                      hintText: 'Email (opsional)',
                      textInputAction: TextInputAction.next,
                      prefixIcon: Icons.email_outlined,
                    ),
                  ],
                  const SizedBox(height: 12),
                  _StitchTextField(
                    controller: _passwordController,
                    hintText: 'Kata Sandi',
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    prefixIcon: Icons.lock_outline_rounded,
                    onSubmitted: (_) => _submit(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        color: p.onSurfaceVariant,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      tooltip: _obscurePassword
                          ? 'Tampilkan kata sandi'
                          : 'Sembunyikan kata sandi',
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                    ),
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
                    label: _isLogin ? 'Masuk' : 'Daftar',
                    fullWidth: true,
                    onPressed: _submitting ? null : _submit,
                  ),
                  const SizedBox(height: 12),
                  IsyaraTactileButton(
                    label: 'Lanjutkan dengan Google',
                    icon: Icons.login_rounded,
                    backgroundColor: p.surface,
                    shadowColor: p.outline,
                    textColor: p.onSurface,
                    borderColor: p.outline,
                    fullWidth: true,
                    onPressed: _submitting ? null : _signInGoogle,
                  ),
                  if (!widget.upgradeFromGuest) ...[
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _submitting ? null : _continueOfflineGuest,
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text(
                        'Masuk Tanpa Akun (Offline)',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: p.secondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthModeSwitcher extends StatelessWidget {
  final bool isLogin;
  final ValueChanged<bool> onChanged;

  const _AuthModeSwitcher({
    required this.isLogin,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.outline, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeTab(
              label: 'MASUK',
              selected: isLogin,
              onTap: () => onChanged(true),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _ModeTab(
              label: 'DAFTAR',
              selected: !isLogin,
              onTap: () => onChanged(false),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.secondary : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: p.secondaryShadow,
                      offset: const Offset(0, 3),
                      blurRadius: 0,
                    ),
                  ]
                : const [],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: selected ? p.onSecondary : p.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _StitchTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final IconData prefixIcon;
  final bool obscureText;
  final TextInputAction textInputAction;
  final Widget? suffixIcon;
  final ValueChanged<String>? onSubmitted;

  const _StitchTextField({
    required this.controller,
    required this.hintText,
    required this.prefixIcon,
    this.obscureText = false,
    this.textInputAction = TextInputAction.next,
    this.suffixIcon,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return TextField(
      controller: controller,
      obscureText: obscureText,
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
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: p.onSurfaceVariant,
        ),
        prefixIcon: Icon(prefixIcon, color: p.onSurfaceVariant),
        suffixIcon: suffixIcon,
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
