import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/isyara_theme.dart';

enum _ShiftMode { off, once, caps }

class IsyaraVirtualKeyboard extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback onSubmit;
  final VoidCallback onClose;
  final Color? accentColor;

  const IsyaraVirtualKeyboard({
    super.key,
    required this.controller,
    this.focusNode,
    required this.onSubmit,
    required this.onClose,
    this.accentColor,
  });

  @override
  State<IsyaraVirtualKeyboard> createState() => _IsyaraVirtualKeyboardState();
}

class _IsyaraVirtualKeyboardState extends State<IsyaraVirtualKeyboard> {
  static const List<String> _alphaRow1 = [
    'q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p',
  ];
  static const List<String> _alphaRow2 = [
    'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l',
  ];
  static const List<String> _alphaRow3 = [
    'z', 'x', 'c', 'v', 'b', 'n', 'm',
  ];

  static const List<String> _symRow1 = [
    '1', '2', '3', '4', '5', '6', '7', '8', '9', '0',
  ];
  static const List<String> _symRow2 = [
    '-', '/', ':', ';', '(', ')', ',', '?', '!', '@',
  ];
  static const List<String> _symRow3 = [
    '"', "'", '+', '=', '&', '_', '%',
  ];

  static const double _keyHeight = 40;
  static const double _rowGap = 5;
  static const double _keyGap = 4;

  bool _symbolMode = false;
  late _ShiftMode _shiftMode;
  DateTime? _lastShiftTap;
  Timer? _backspaceTimer;

  @override
  void initState() {
    super.initState();
    _shiftMode =
        widget.controller.text.isEmpty ? _ShiftMode.once : _ShiftMode.off;
    widget.controller.addListener(_handleControllerChanged);
  }

  @override
  void didUpdateWidget(covariant IsyaraVirtualKeyboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerChanged);
      widget.controller.addListener(_handleControllerChanged);
      if (widget.controller.text.isEmpty && !_symbolMode) {
        _shiftMode = _ShiftMode.once;
      }
    }
  }

  @override
  void dispose() {
    _stopBackspaceRepeat();
    widget.controller.removeListener(_handleControllerChanged);
    super.dispose();
  }

  void _handleControllerChanged() {
    if (!mounted) return;
    if (widget.controller.text.isEmpty &&
        !_symbolMode &&
        _shiftMode == _ShiftMode.off) {
      setState(() => _shiftMode = _ShiftMode.once);
    }
  }

  void _ensureFocus() {
    final node = widget.focusNode;
    if (node != null && !node.hasFocus) {
      node.requestFocus();
    }
  }

  bool _shouldCapitalizeAfterSpace(String beforeCursor) {
    final trimmed = beforeCursor.trimRight();
    if (trimmed.isEmpty) return true;
    final lastChar = trimmed[trimmed.length - 1];
    return lastChar == '.' || lastChar == '?' || lastChar == '!';
  }

  void _insertText(String raw) {
    _ensureFocus();
    HapticFeedback.selectionClick();

    final isSingleLetter =
        !_symbolMode && raw.length == 1 && RegExp(r'[a-zA-Z]').hasMatch(raw);
    final charToInsert =
        isSingleLetter && _shiftMode != _ShiftMode.off ? raw.toUpperCase() : raw;

    final value = widget.controller.value;
    final text = value.text;
    final selection = value.selection;
    final start =
        selection.isValid && selection.start >= 0 ? selection.start : text.length;
    final end =
        selection.isValid && selection.end >= start ? selection.end : text.length;

    final nextText = text.replaceRange(start, end, charToInsert);
    final nextOffset = start + charToInsert.length;

    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextOffset),
      composing: TextRange.empty,
    );

    if (isSingleLetter && _shiftMode == _ShiftMode.once) {
      setState(() => _shiftMode = _ShiftMode.off);
    } else if (charToInsert == ' ' && !_symbolMode && _shiftMode == _ShiftMode.off) {
      final beforeSpace = nextText.substring(0, start);
      if (_shouldCapitalizeAfterSpace(beforeSpace)) {
        setState(() => _shiftMode = _ShiftMode.once);
      }
    }
  }

  void _backspace() {
    _ensureFocus();
    HapticFeedback.selectionClick();

    final value = widget.controller.value;
    final text = value.text;
    if (text.isEmpty) {
      _stopBackspaceRepeat();
      if (!_symbolMode && _shiftMode != _ShiftMode.once) {
        setState(() => _shiftMode = _ShiftMode.once);
      }
      return;
    }

    final selection = value.selection;
    var start =
        selection.isValid && selection.start >= 0 ? selection.start : text.length;
    var end =
        selection.isValid && selection.end >= start ? selection.end : text.length;

    if (start == end) {
      if (start == 0) return;
      final lastUnit = text.codeUnitAt(start - 1);
      final isLowSurrogate = lastUnit >= 0xDC00 && lastUnit <= 0xDFFF;
      final isPair = isLowSurrogate &&
          start >= 2 &&
          text.codeUnitAt(start - 2) >= 0xD800 &&
          text.codeUnitAt(start - 2) <= 0xDBFF;
      start -= isPair ? 2 : 1;
    }

    final nextText = text.replaceRange(start, end, '');
    widget.controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start),
      composing: TextRange.empty,
    );

    if (nextText.isEmpty) {
      _stopBackspaceRepeat();
      if (!_symbolMode && _shiftMode != _ShiftMode.once) {
        setState(() => _shiftMode = _ShiftMode.once);
      }
    }
  }

  void _startBackspaceRepeat() {
    _stopBackspaceRepeat();
    _backspace();
    _backspaceTimer = Timer.periodic(
      const Duration(milliseconds: 70),
      (_) {
        if (!mounted) {
          _stopBackspaceRepeat();
          return;
        }
        _backspace();
      },
    );
  }

  void _stopBackspaceRepeat() {
    _backspaceTimer?.cancel();
    _backspaceTimer = null;
  }

  void _toggleShift() {
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    final isDoubleTap = _lastShiftTap != null &&
        now.difference(_lastShiftTap!) <= const Duration(milliseconds: 350);
    _lastShiftTap = now;

    setState(() {
      if (_shiftMode == _ShiftMode.caps) {
        _shiftMode = _ShiftMode.off;
      } else if (_shiftMode == _ShiftMode.once) {
        _shiftMode = isDoubleTap ? _ShiftMode.caps : _ShiftMode.off;
      } else {
        _shiftMode = _ShiftMode.once;
      }
    });
  }

  void _toggleSymbolMode() {
    HapticFeedback.selectionClick();
    setState(() {
      _symbolMode = !_symbolMode;
      if (!_symbolMode && widget.controller.text.isEmpty) {
        _shiftMode = _ShiftMode.once;
      }
    });
  }

  String _displayChar(String raw) {
    if (!_symbolMode && _shiftMode != _ShiftMode.off) {
      return raw.toUpperCase();
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final accent = widget.accentColor ?? p.secondary;
    final accentShadow = widget.accentColor == null
        ? p.secondaryShadow
        : Color.lerp(widget.accentColor!, p.outline, 0.38)!;
    final actionBg = p.isDark || p.isHighContrast
        ? p.outline.withValues(alpha: 0.4)
        : IsyaraColors.swanGray;

    final row1Keys = _symbolMode ? _symRow1 : _alphaRow1;
    final row2Keys = _symbolMode ? _symRow2 : _alphaRow2;
    final row3Keys = _symbolMode ? _symRow3 : _alphaRow3;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(5, 8, 5, 8),
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        border: Border(
          top: BorderSide(color: p.outline, width: 1.5),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1
          Row(
            children: _buildKeyRow(
              row1Keys,
              p: p,
              isUpper: !_symbolMode && _shiftMode != _ShiftMode.off,
            ),
          ),
          const SizedBox(height: _rowGap),

          // Row 2
          Row(
            children: [
              if (!_symbolMode) const Spacer(flex: 5),
              ..._buildKeyRow(
                row2Keys,
                p: p,
                isUpper: !_symbolMode && _shiftMode != _ShiftMode.off,
              ),
              if (!_symbolMode) const Spacer(flex: 5),
            ],
          ),
          const SizedBox(height: _rowGap),

          // Row 3
          Row(
            children: [
              Expanded(
                flex: 15,
                child: _symbolMode
                    ? _KeyboardKey(
                        height: _keyHeight,
                        backgroundColor: actionBg,
                        borderColor: p.outline,
                        shadowColor: p.outline,
                        semanticLabel: 'Huruf',
                        onTap: _toggleSymbolMode,
                        child: Text(
                          'ABC',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: p.onSurface,
                          ),
                        ),
                      )
                    : _KeyboardKey(
                        height: _keyHeight,
                        backgroundColor:
                            _shiftMode == _ShiftMode.off ? actionBg : accent,
                        borderColor:
                            _shiftMode == _ShiftMode.off ? p.outline : accentShadow,
                        shadowColor:
                            _shiftMode == _ShiftMode.off ? p.outline : accentShadow,
                        semanticLabel: 'Shift',
                        onTap: _toggleShift,
                        child: Icon(
                          _shiftMode == _ShiftMode.caps
                              ? Icons.keyboard_capslock_rounded
                              : Icons.arrow_upward_rounded,
                          size: 20,
                          color: _shiftMode == _ShiftMode.off
                              ? p.onSurface
                              : p.onSecondary,
                        ),
                      ),
              ),
              const SizedBox(width: _keyGap),
              ..._buildKeyRow(
                row3Keys,
                p: p,
                isUpper: !_symbolMode && _shiftMode != _ShiftMode.off,
              ),
              const SizedBox(width: _keyGap),
              Expanded(
                flex: 15,
                child: _KeyboardKey(
                  height: _keyHeight,
                  backgroundColor: actionBg,
                  borderColor: p.outline,
                  shadowColor: p.outline,
                  semanticLabel: 'Hapus',
                  onTap: _backspace,
                  onLongPressStart: _startBackspaceRepeat,
                  onLongPressEnd: _stopBackspaceRepeat,
                  child: Icon(
                    Icons.backspace_outlined,
                    size: 19,
                    color: p.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: _rowGap),

          // Row 4
          Row(
            children: [
              Expanded(
                flex: 15,
                child: _KeyboardKey(
                  height: _keyHeight,
                  backgroundColor: actionBg,
                  borderColor: p.outline,
                  shadowColor: p.outline,
                  semanticLabel: _symbolMode ? 'Huruf' : 'Simbol dan angka',
                  onTap: _toggleSymbolMode,
                  child: Text(
                    _symbolMode ? 'ABC' : '123',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: p.onSurface,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: _keyGap),
              Expanded(
                flex: 12,
                child: _KeyboardKey(
                  height: _keyHeight,
                  backgroundColor: actionBg,
                  borderColor: p.outline,
                  shadowColor: p.outline,
                  semanticLabel: 'Tutup keyboard',
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onClose();
                  },
                  child: Icon(
                    Icons.keyboard_hide_rounded,
                    size: 19,
                    color: p.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: _keyGap),
              Expanded(
                flex: 41,
                child: _KeyboardKey(
                  height: _keyHeight,
                  backgroundColor: p.surface,
                  borderColor: p.outline,
                  shadowColor: p.outline,
                  semanticLabel: 'Spasi',
                  onTap: () => _insertText(' '),
                  child: Text(
                    'Spasi',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: p.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: _keyGap),
              Expanded(
                flex: 10,
                child: _KeyboardKey(
                  height: _keyHeight,
                  backgroundColor: p.surface,
                  borderColor: p.outline,
                  shadowColor: p.outline,
                  semanticLabel: '.',
                  onTap: () => _insertText('.'),
                  child: Text(
                    '.',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: p.onSurface,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: _keyGap),
              Expanded(
                flex: 22,
                child: _KeyboardKey(
                  height: _keyHeight,
                  backgroundColor: accent,
                  borderColor: accentShadow,
                  shadowColor: accentShadow,
                  semanticLabel: 'Kirim',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    widget.onSubmit();
                  },
                  child: Icon(
                    Icons.send_rounded,
                    size: 19,
                    color: p.onSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildKeyRow(
    List<String> keys, {
    required IsyaraPalette p,
    required bool isUpper,
  }) {
    final children = <Widget>[];
    for (var i = 0; i < keys.length; i++) {
      final raw = keys[i];
      final label = isUpper ? _displayChar(raw) : raw;
      children.add(
        Expanded(
          flex: 10,
          child: _KeyboardKey(
            height: _keyHeight,
            backgroundColor: p.surface,
            borderColor: p.outline,
            shadowColor: p.outline,
            semanticLabel: label,
            onTap: () => _insertText(raw),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: p.onSurface,
              ),
            ),
          ),
        ),
      );
      if (i < keys.length - 1) {
        children.add(const SizedBox(width: _keyGap));
      }
    }
    return children;
  }
}

class _KeyboardKey extends StatefulWidget {
  final double height;
  final Color backgroundColor;
  final Color borderColor;
  final Color shadowColor;
  final String semanticLabel;
  final VoidCallback onTap;
  final VoidCallback? onLongPressStart;
  final VoidCallback? onLongPressEnd;
  final Widget child;

  const _KeyboardKey({
    required this.height,
    required this.backgroundColor,
    required this.borderColor,
    required this.shadowColor,
    required this.semanticLabel,
    required this.onTap,
    this.onLongPressStart,
    this.onLongPressEnd,
    required this.child,
  });

  @override
  State<_KeyboardKey> createState() => _KeyboardKeyState();
}

class _KeyboardKeyState extends State<_KeyboardKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final fill = _pressed
        ? Color.lerp(widget.backgroundColor, p.onSurface, 0.14)!
        : widget.backgroundColor;

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        onLongPressStart: widget.onLongPressStart == null
            ? null
            : (_) {
                setState(() => _pressed = true);
                widget.onLongPressStart!();
              },
        onLongPressEnd: widget.onLongPressEnd == null
            ? null
            : (_) {
                setState(() => _pressed = false);
                widget.onLongPressEnd!();
              },
        onLongPressCancel: widget.onLongPressEnd == null
            ? null
            : () {
                setState(() => _pressed = false);
                widget.onLongPressEnd!();
              },
        child: Transform.translate(
          offset: Offset(0, _pressed ? 1.5 : 0),
          child: Container(
            height: widget.height,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: widget.borderColor,
                width: p.isHighContrast ? 1.5 : 1,
              ),
              boxShadow: _pressed
                  ? null
                  : [
                      BoxShadow(
                        color: widget.shadowColor,
                        offset: const Offset(0, 2),
                        blurRadius: 0,
                      ),
                    ],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
