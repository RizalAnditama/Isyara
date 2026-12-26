import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/sign_system_pack.dart';
import '../services/sign_pack_manager.dart';
import '../services/sign_pack_registry_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

/// In-app catalog for commercial-safe ASEAN Sign System packs.
/// Displays bundle size, reviewer attribution, license, and tactile install/rollback/uninstall controls.
class SignPackCatalogScreen extends StatefulWidget {
  final Directory? packsRootOverride;

  const SignPackCatalogScreen({
    super.key,
    this.packsRootOverride,
  });

  @override
  State<SignPackCatalogScreen> createState() => _SignPackCatalogScreenState();
}

class _SignPackCatalogScreenState extends State<SignPackCatalogScreen> {
  late final SignPackRegistryService _registry;
  late List<SignPackRegistryEntry> _entries;
  String? _busyPackId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _registry = _readOrFallback(
      () => context.read<SignPackRegistryService>(),
      SignPackRegistryService(),
    );
    _entries = _registry.buildAseanSeedCatalog();
  }

  T _readOrFallback<T>(T Function() reader, T fallback) {
    try {
      return reader();
    } catch (_) {
      return fallback;
    }
  }

  SignPackManager _resolveManager(BuildContext context, {bool listen = false}) {
    try {
      return Provider.of<SignPackManager>(context, listen: listen);
    } catch (_) {
      return SignPackManager(packsRootOverride: widget.packsRootOverride);
    }
  }

  Future<void> _runPackAction(
    SignPackRegistryEntry entry,
    Future<void> Function(SignPackManager manager) action,
  ) async {
    final manager = _resolveManager(context);
    setState(() {
      _busyPackId = entry.signSystemId;
      _errorMessage = null;
    });
    try {
      await action(manager);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _busyPackId = null);
    }
  }

  Future<void> _install(SignPackRegistryEntry entry) => _runPackAction(
        entry,
        (manager) => _registry.installEntry(
          entry,
          manager: manager,
          packsRootOverride: widget.packsRootOverride,
        ),
      );

  Future<void> _rollback(SignPackRegistryEntry entry) => _runPackAction(
        entry,
        (manager) => widget.packsRootOverride != null
            ? manager.rollbackPackToRoot(
                entry.signSystemId,
                widget.packsRootOverride!,
              )
            : manager.rollbackPack(entry.signSystemId),
      );

  Future<void> _uninstall(SignPackRegistryEntry entry) {
    final appState = context.read<AppState>();
    return _runPackAction(entry, (manager) async {
      if (widget.packsRootOverride != null) {
        await manager.uninstallPackFromRoot(
          entry.signSystemId,
          widget.packsRootOverride!,
        );
      } else {
        await manager.uninstallPack(entry.signSystemId);
      }
      if (appState.settings.signSystemId == entry.signSystemId) {
        await appState.updateSettings(
          appState.settings.copyWith(signSystemId: 'bisindo'),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final manager = _resolveManager(context, listen: true);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  IsyaraIconButton(
                    icon: Icons.arrow_back_rounded,
                    semanticLabel: 'Kembali',
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Katalog Paket ASEAN',
                      style: textTheme.headlineSmall?.copyWith(
                        color: p.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_errorMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.error, width: 2),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: p.onErrorContainer,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: textTheme.labelSmall?.copyWith(
                            color: p.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: _entries.isEmpty
                  ? Center(
                      child: Text(
                        'Belum ada paket tersedia.',
                        style: textTheme.bodyLarge?.copyWith(
                          color: p.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: _entries.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (ctx, idx) {
                        final entry = _entries[idx];
                        final InstalledSignPack? installed =
                            manager.getPack(entry.signSystemId);
                        final isInstalled = installed != null;
                        final isActive =
                            appState.settings.signSystemId == entry.signSystemId;
                        final canRollback =
                            manager.canRollback(entry.signSystemId);
                        final isBusy = _busyPackId == entry.signSystemId;

                        return IsyaraCard(
                          padding: const EdgeInsets.all(16),
                          borderColor: isActive ? p.primaryBright : p.outline,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      entry.displayName,
                                      style: textTheme.titleMedium?.copyWith(
                                        color: p.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    entry.formattedSize,
                                    style: textTheme.labelSmall?.copyWith(
                                      color: p.secondary,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${entry.license} • ${entry.validationStatus} • v${isInstalled ? installed.manifest.packVersion : entry.packVersion}',
                                style: textTheme.labelSmall?.copyWith(
                                  color: p.onSurfaceVariant,
                                ),
                              ),
                              if (entry.reviewers.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Reviewer: ${entry.reviewers.join(', ')}',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: p.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              if (isBusy)
                                const SizedBox(
                                  height: 52,
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (!isInstalled)
                                      IsyaraTactileButton(
                                        label: 'Pasang',
                                        icon: Icons.download_rounded,
                                        backgroundColor: p.primary,
                                        shadowColor: p.primaryShadow,
                                        textColor: p.onPrimary,
                                        onPressed: () => _install(entry),
                                      )
                                    else ...[
                                      if (isActive)
                                        Container(
                                          constraints: const BoxConstraints(
                                            minHeight: 52,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.primaryContainer,
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            border: Border.all(
                                              color: p.primaryBright,
                                              width: 2,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.check_circle_rounded,
                                                color: p.onPrimaryContainer,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                'AKTIF',
                                                style: textTheme.labelLarge
                                                    ?.copyWith(
                                                  color: p.onPrimaryContainer,
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      else
                                        IsyaraTactileButton(
                                          label: 'Aktifkan',
                                          icon: Icons.check_rounded,
                                          backgroundColor: p.secondary,
                                          shadowColor: p.secondaryShadow,
                                          textColor: p.onSecondary,
                                          onPressed: () =>
                                              appState.updateSettings(
                                            appState.settings.copyWith(
                                              signSystemId: entry.signSystemId,
                                            ),
                                          ),
                                        ),
                                      if (canRollback)
                                        IsyaraTactileButton(
                                          label: 'Rollback',
                                          icon: Icons.history_rounded,
                                          backgroundColor: p.surface,
                                          shadowColor: p.outline,
                                          borderColor: p.outline,
                                          textColor: p.onSurface,
                                          onPressed: () => _rollback(entry),
                                        ),
                                      IsyaraTactileButton(
                                        label: 'Hapus',
                                        icon: Icons.delete_outline_rounded,
                                        backgroundColor: p.surface,
                                        shadowColor: p.error,
                                        borderColor: p.error,
                                        textColor: p.error,
                                        onPressed: () => _uninstall(entry),
                                      ),
                                    ],
                                  ],
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
