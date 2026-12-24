import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/bisindo_curriculum.dart';
import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

enum _KamusCategory { semua, sapaan, keluarga, layanan, dialekku }

class KamusIsyaratScreen extends StatefulWidget {
  final bool embedded;

  const KamusIsyaratScreen({super.key, this.embedded = false});

  @override
  State<KamusIsyaratScreen> createState() => _KamusIsyaratScreenState();
}

class _KamusIsyaratScreenState extends State<KamusIsyaratScreen> {
  static const List<({_KamusCategory id, String label})> _categories = [
    (id: _KamusCategory.semua, label: 'Semua'),
    (id: _KamusCategory.sapaan, label: 'Sapaan'),
    (id: _KamusCategory.keluarga, label: 'Keluarga'),
    (id: _KamusCategory.layanan, label: 'Layanan'),
    (id: _KamusCategory.dialekku, label: 'Dialekku'),
  ];

  final TextEditingController _searchController = TextEditingController();
  _KamusCategory _selectedCategory = _KamusCategory.semua;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<_DictionaryTileItem> _buildFilteredItems(AppState appState) {
    final q = _query.trim().toLowerCase();
    final items = <_DictionaryTileItem>[];

    if (_selectedCategory == _KamusCategory.semua ||
        _selectedCategory == _KamusCategory.dialekku) {
      for (final dialect in appState.customDialects) {
        if (q.isEmpty || dialect.word.toLowerCase().contains(q)) {
          items.add(_DialectTileItem(dialect));
        }
      }
    }

    if (_selectedCategory != _KamusCategory.dialekku) {
      final sysId = appState.settings.signSystemId;
      final localeCode = appState.settings.appLocaleCode;
      for (final word in SignSystemCatalog.wordsFor(sysId)) {
        final matchesCat = switch (_selectedCategory) {
          _KamusCategory.semua => true,
          _KamusCategory.sapaan => word.category == WordCategory.sapaan,
          _KamusCategory.keluarga => word.category == WordCategory.keluarga,
          _KamusCategory.layanan => word.category == WordCategory.layanan,
          _KamusCategory.dialekku => false,
        };
        if (!matchesCat) continue;

        final locLabel = word.labelForLocale(localeCode).toLowerCase();
        final matchesQuery = q.isEmpty ||
            word.label.toLowerCase().contains(q) ||
            locLabel.contains(q) ||
            word.gloss.toLowerCase().contains(q);
        if (matchesQuery) {
          final isMastered = appState.isWordCompleted(word.id);
          final isUnlocked = appState.isWordUnlocked(word.id);
          items.add(
            _BisindoTileItem(
              word: word,
              isMastered: isMastered,
              isUnlocked: isUnlocked,
              isActive: isUnlocked && !isMastered,
            ),
          );
        }
      }
    }

    return items;
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final filteredItems = _buildFilteredItems(appState);

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        top: !widget.embedded,
        bottom: false,
        child: Column(
          children: [
            if (!widget.embedded) const IsyaraGamifiedHeader(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Search + "+ Dialek" CTA
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (value) => setState(() => _query = value),
                          textInputAction: TextInputAction.search,
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: p.onSurface,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Cari kosakata...',
                            hintStyle: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: p.onSurfaceVariant,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              color: p.onSurfaceVariant,
                            ),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    icon: Icon(
                                      Icons.clear_rounded,
                                      color: p.onSurfaceVariant,
                                    ),
                                    tooltip: 'Hapus pencarian',
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _query = '');
                                    },
                                  ),
                            filled: true,
                            fillColor: p.surfaceContainer,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: p.outline, width: 2),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(
                                color: p.secondary,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _AddDialectButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, '/dialek-pribadi'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Category Filter Buttons
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: _categories.map((cat) {
                        final selected = cat.id == _selectedCategory;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _CategoryFilterChip(
                            label: cat.label,
                            selected: selected,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedCategory = cat.id);
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (filteredItems.isEmpty)
                    _buildEmptyState(p)
                  else
                    ..._buildTwoColumnRows(filteredItems),
                ],
              ),
            ),
            if (!widget.embedded) const IsyaraBottomNav(activeIndex: 2),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildTwoColumnRows(List<_DictionaryTileItem> items) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      final first = items[i];
      final second = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _buildItemTile(first)),
                const SizedBox(width: 12),
                Expanded(
                  child: second != null
                      ? _buildItemTile(second)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return rows;
  }

  Widget _buildItemTile(_DictionaryTileItem item) {
    return switch (item) {
      _BisindoTileItem b => _BisindoWordCard(
          word: b.word,
          isMastered: b.isMastered,
          isUnlocked: b.isUnlocked,
          isActive: b.isActive,
          onTap: b.isUnlocked
              ? () => Navigator.pushNamed(
                    context,
                    '/lesson-demo',
                    arguments: b.word,
                  )
              : null,
        ),
      _DialectTileItem d => _CustomDialectCard(
          entry: d.entry,
          onTap: () => Navigator.pushNamed(context, '/dialek-pribadi'),
        ),
    };
  }

  Widget _buildEmptyState(IsyaraPalette p) {
    final isDialekTab = _selectedCategory == _KamusCategory.dialekku;
    return IsyaraCard(
      backgroundColor: p.surfaceContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            isDialekTab ? Icons.fingerprint_rounded : Icons.search_off_rounded,
            size: 40,
            color: p.secondary,
          ),
          const SizedBox(height: 8),
          Text(
            isDialekTab ? 'Belum ada Dialek' : 'Tidak ditemukan',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Fredoka',
              fontFamilyFallback: const ['Nunito'],
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: p.onSurface,
            ),
          ),
          const SizedBox(height: 14),
          IsyaraTactileButton(
            label: isDialekTab ? 'Rekam Dialek' : 'Tampilkan Semua',
            icon: isDialekTab ? Icons.add_rounded : Icons.refresh_rounded,
            fullWidth: true,
            backgroundColor: isDialekTab ? p.primary : p.secondary,
            shadowColor: isDialekTab ? p.primaryShadow : p.secondaryShadow,
            textColor: isDialekTab ? p.onPrimary : p.onSecondary,
            onPressed: () {
              if (isDialekTab) {
                Navigator.pushNamed(context, '/dialek-pribadi');
              } else {
                _searchController.clear();
                setState(() {
                  _query = '';
                  _selectedCategory = _KamusCategory.semua;
                });
              }
            },
          ),
        ],
      ),
    );
  }
}

sealed class _DictionaryTileItem {
  const _DictionaryTileItem();
}

class _BisindoTileItem extends _DictionaryTileItem {
  final BisindoWord word;
  final bool isMastered;
  final bool isUnlocked;
  final bool isActive;

  const _BisindoTileItem({
    required this.word,
    required this.isMastered,
    required this.isUnlocked,
    required this.isActive,
  });
}

class _DialectTileItem extends _DictionaryTileItem {
  final CustomDialectEntry entry;

  const _DialectTileItem(this.entry);
}

class _AddDialectButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _AddDialectButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Semantics(
      button: true,
      label: 'Tambah Dialek Pribadi',
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onPressed();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: p.primary,
            borderRadius: BorderRadius.circular(16),
            border: p.isHighContrast
                ? Border.all(color: p.outline, width: 2)
                : null,
            boxShadow: [
              BoxShadow(
                color: p.primaryShadow,
                offset: const Offset(0, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Text(
            '+ Dialek',
            style: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: p.onPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final bg = selected ? p.secondary : p.surface;
    final fg = selected ? p.onSecondary : p.onSurface;
    final borderColor = selected ? p.secondaryShadow : p.outline;

    return Semantics(
      button: true,
      selected: selected,
      label: 'Kategori $label',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: p.isHighContrast && selected ? p.outline : borderColor,
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: borderColor,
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

class _BisindoWordCard extends StatelessWidget {
  final BisindoWord word;
  final bool isMastered;
  final bool isUnlocked;
  final bool isActive;
  final VoidCallback? onTap;

  const _BisindoWordCard({
    required this.word,
    required this.isMastered,
    required this.isUnlocked,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final Color bg = !isUnlocked
        ? p.surfaceContainer
        : (isActive ? p.primaryContainer : p.surface);
    final Color border = isActive ? p.primaryBright : p.outline;
    final Color shadow = isActive ? p.primaryShadow : p.outline;
    final Color titleColor = !isUnlocked
        ? p.onSurfaceVariant
        : (isActive ? p.onPrimaryContainer : p.onSurface);
    final Color iconColor = !isUnlocked
        ? p.disabled
        : (isActive
            ? p.onPrimaryContainer
            : switch (word.category) {
                WordCategory.sapaan => p.primary,
                WordCategory.keluarga => p.beetle,
                WordCategory.layanan => p.secondary,
                WordCategory.umum => p.streak,
              });

    return IsyaraCard(
      backgroundColor: bg,
      borderColor: border,
      shadowColor: shadow,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 84),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(
                  isyaraIconFromKey(word.iconKey),
                  size: 26,
                  color: iconColor,
                ),
                if (isMastered)
                  Semantics(
                    label: 'Dikuasai',
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: p.primary,
                    ),
                  )
                else if (!isUnlocked)
                  Semantics(
                    label: 'Terkunci',
                    child: Icon(
                      Icons.lock_rounded,
                      size: 18,
                      color: p.disabled,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              word.labelForLocale(context.read<AppState>().settings.appLocaleCode),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Fredoka',
                fontFamilyFallback: const ['Nunito'],
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: titleColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomDialectCard extends StatelessWidget {
  final CustomDialectEntry entry;
  final VoidCallback onTap;

  const _CustomDialectCard({
    required this.entry,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return IsyaraCard(
      backgroundColor: p.surface,
      borderColor: p.beetle,
      shadowColor: p.outline,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 84),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(
              Icons.fingerprint_rounded,
              size: 26,
              color: p.beetle,
            ),
            const SizedBox(height: 12),
            Text(
              entry.word,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Fredoka',
                fontFamilyFallback: const ['Nunito'],
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: p.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
