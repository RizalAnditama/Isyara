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
/// Displays bundle size, reviewer attribution, license, and install/rollback/uninstall controls.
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
    try {
      _registry = context.read<SignPackRegistryService>();
    } catch (_) {
      _registry = SignPackRegistryService();
    }
    _entries = _registry.buildAseanSeedCatalog();
  }

  SignPackManager _resolveManager(BuildContext context) {
    try {
      return context.read<SignPackManager>();
    } catch (_) {
      return SignPackManager();
    }
  }

  Future<void> _install(SignPackRegistryEntry entry) async {
    final manager = _resolveManager(context);
    setState(() {
      _busyPackId = entry.signSystemId;
      _errorMessage = null;
    });
    try {
      await _registry.installEntry(
        entry,
        manager: manager,
        packsRootOverride: widget.packsRootOverride,
      );
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    } finally {
      if (mounted) setState(() => _busyPackId = null);
    }
  }

  Future<void> _rollback(SignPackRegistryEntry entry) async {
    final manager = _resolveManager(context);
    setState(() {
      _busyPackId = entry.signSystemId;
      _errorMessage = null;
    });
    try {
      if (widget.packsRootOverride != null) {
        await manager.rollbackPackToRoot(
          entry.signSystemId,
          widget.packsRootOverride!,
        );
      } else {
        await manager.rollbackPack(entry.signSystemId);
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    } finally {
      if (mounted) setState(() => _busyPackId = null);
    }
  }

  Future<void> _uninstall(SignPackRegistryEntry entry) async {
    final manager = _resolveManager(context);
    final appState = context.read<AppState>();
    setState(() {
      _busyPackId = entry.signSystemId;
      _errorMessage = null;
    });
    try {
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
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    } finally {
      if (mounted) setState(() => _busyPackId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final manager = _resolveManager(context);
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
                    color: p.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.error, width: 2),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: textTheme.bodyMedium?.copyWith(color: p.error),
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
                                style: textTheme.bodyMedium?.copyWith(
                                  fontSize: 13,
                                  color: p.onSurfaceVariant,
                                ),
                              ),
                              if (entry.reviewers.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Reviewer: ${entry.reviewers.join(', ')}',
                                  style: textTheme.bodyMedium?.copyWith(
                                    fontSize: 13,
                                    color: p.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              if (isBusy)
                                const SizedBox(
                                  height: 48,
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    if (!isInstalled)
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          minimumSize: const Size(110, 48),
                                          backgroundColor: p.primary,
                                          foregroundColor: p.onPrimary,
                                        ),
                                        onPressed: () => _install(entry),
                                        child: const Text('Pasang'),
                                      )
                                    else ...[
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          minimumSize: const Size(110, 48),
                                          backgroundColor: isActive
                                              ? p.primaryContainer
                                              : p.secondary,
                                          foregroundColor: isActive
                                              ? p.onPrimaryContainer
                                              : p.onSecondary,
                                        ),
                                        onPressed: isActive
                                            ? null
                                            : () => appState.updateSettings(
                                                  appState.settings.copyWith(
                                                    signSystemId:
                                                        entry.signSystemId,
                                                  ),
                                                ),
                                        child: Text(
                                          isActive ? 'Aktif' : 'Aktifkan',
                                        ),
                                      ),
                                      if (canRollback)
                                        OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(96, 48),
                                          ),
                                          onPressed: () => _rollback(entry),
                                          child: const Text('Rollback'),
                                        ),
                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(90, 48),
                                          foregroundColor: p.error,
                                        ),
                                        onPressed: () => _uninstall(entry),
                                        child: const Text('Hapus'),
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
