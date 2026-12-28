import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/constants.dart';
import '../core/theme.dart';

/// Inserimento del PIN. Ogni cifra compare come una forma diversa: dipende
/// solo dalla posizione, quindi non rivela nulla del PIN.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.title,
    this.message,
    this.isError = false,
    required this.onSubmit,
    this.isBusy = false,
    this.isDisabled = false,
    this.onBiometrics,
    this.onForgot,
  });

  final String title;
  final String? message;
  final bool isError;
  final ValueChanged<String> onSubmit;

  /// Verifica in corso.
  final bool isBusy;

  /// Tastierino bloccato per i troppi tentativi.
  final bool isDisabled;

  /// Se presente, il tasto dell'impronta compare finché il PIN è vuoto.
  final VoidCallback? onBiometrics;

  /// Se presente, mostra "PIN dimenticato?" sotto il tastierino.
  final VoidCallback? onForgot;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';

  bool get _enabled => !widget.isBusy && !widget.isDisabled;

  void _add(String digit) {
    if (_pin.length < pinMaxLength) setState(() => _pin += digit);
  }

  void _delete() => setState(() => _pin = _pin.substring(0, _pin.length - 1));

  void _submit() {
    final pin = _pin;
    setState(() => _pin = '');
    widget.onSubmit(pin);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 12.0;
      final key = math
          .min(
            (box.maxHeight - (widget.onForgot == null ? 230 : 290)) / 4 - gap,
            (box.maxWidth - 96) / 3,
          )
          .clamp(48.0, 84.0);
      return SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _header(context),
              Padding(
                padding: EdgeInsets.only(
                  bottom: widget.onForgot == null ? 24 : 12,
                ),
                child: Column(
                  children: [
                    for (final row in const ['123', '456', '789'])
                      _row(gap, [
                        for (final digit in row.split('')) _digit(digit, key),
                      ]),
                    _row(gap, [
                      _leftKey(key),
                      _digit('0', key),
                      _PadKey(
                        size: key,
                        label: 'Conferma',
                        filled: true,
                        onTap: _enabled && _pin.length >= pinMinLength
                            ? _submit
                            : null,
                        child: const Icon(Icons.arrow_forward_rounded),
                      ),
                    ]),
                    if (widget.onForgot != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: TextButton(
                          onPressed: widget.isBusy ? null : widget.onForgot,
                          child: const Text('PIN dimenticato?'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _header(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Column(
        children: [
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: context.text.headlineMedium,
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              widget.message ?? '',
              textAlign: TextAlign.center,
              style: context.text.bodyLarge!.copyWith(
                color: widget.isError ? c.error : c.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 28,
            child: widget.isBusy
                ? const SizedBox.square(
                    dimension: 28,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  )
                : Semantics(
                    label: '${_pin.length} cifre inserite',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < pinMaxLength; i++)
                          _PinMark(index: i, isFilled: i < _pin.length),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _row(double gap, List<Widget> keys) => Padding(
    padding: EdgeInsets.only(top: gap),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: gap * 1.5,
      children: keys,
    ),
  );

  Widget _digit(String digit, double size) => _PadKey(
    size: size,
    label: digit,
    onTap: _enabled ? () => _add(digit) : null,
    child: Text(digit, style: context.text.headlineMedium),
  );

  Widget _leftKey(double size) {
    if (_pin.isNotEmpty) {
      return _PadKey(
        size: size,
        label: 'Cancella',
        flat: true,
        onTap: _delete,
        child: const Icon(Icons.backspace_outlined),
      );
    }
    if (widget.onBiometrics == null) return SizedBox.square(dimension: size);
    return _PadKey(
      size: size,
      label: 'Sblocca con la biometria',
      flat: true,
      onTap: widget.isBusy ? null : widget.onBiometrics,
      child: Icon(
        Icons.fingerprint_rounded,
        size: 32,
        color: context.colors.primary,
      ),
    );
  }
}

/// Tasto tondo che si squadra mentre è premuto.
class _PadKey extends StatefulWidget {
  const _PadKey({
    required this.size,
    required this.label,
    this.filled = false,
    this.flat = false,
    required this.onTap,
    required this.child,
  });

  final double size;
  final String label;
  final bool filled;
  final bool flat;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_PadKey> createState() => _PadKeyState();
}

class _PadKeyState extends State<_PadKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = widget.onTap != null;
    final (background, foreground) = switch (widget) {
      _PadKey(flat: true) => (Colors.transparent, c.onSurfaceVariant),
      _PadKey(filled: true) when enabled => (c.primary, c.onPrimary),
      _ when enabled => (c.surfaceBright, c.onSurface),
      _ => (
        c.surfaceContainerHighest.withValues(alpha: 0.5),
        c.onSurface.withValues(alpha: 0.38),
      ),
    };
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        width: widget.size,
        height: widget.size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _pressed && !widget.filled ? c.primaryContainer : background,
          borderRadius: BorderRadius.circular(
            _pressed ? widget.size * 0.28 : widget.size / 2,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            onTapDown: (_) => HapticFeedback.lightImpact(),
            onHighlightChanged: (value) => setState(() => _pressed = value),
            child: Center(
              child: DefaultTextStyle.merge(
                style: TextStyle(color: foreground),
                child: IconTheme.merge(
                  data: IconThemeData(color: foreground, size: 28),
                  child: enabled || widget.filled
                      ? widget.child
                      : Opacity(opacity: 0.38, child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinMark extends StatelessWidget {
  const _PinMark({required this.index, required this.isFilled});

  final int index;
  final bool isFilled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 36,
      child: Center(
        child: TweenAnimationBuilder(
          tween: Tween(end: isFilled ? 1.0 : 0.0),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: isFilled ? Curves.easeOutBack : Curves.easeOut,
          builder: (context, t, _) => CustomPaint(
            size: const Size.square(28),
            painter: _MarkPainter(
              index: index,
              t: t,
              color: c.primary,
              emptyColor: c.outlineVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter({
    required this.index,
    required this.t,
    required this.color,
    required this.emptyColor,
  });

  final int index;
  final double t;
  final Color color;
  final Color emptyColor;

  /// Lobi, profondità e rotazione di ciascuna forma.
  static const _shapes = [
    (lobes: 4, depth: 0.16, turn: math.pi / 4),
    (lobes: 8, depth: 0.09, turn: 0.0),
    (lobes: 3, depth: 0.13, turn: -math.pi / 2),
    (lobes: 5, depth: 0.12, turn: -math.pi / 2),
    (lobes: 2, depth: 0.20, turn: -math.pi / 4),
    (lobes: 6, depth: 0.13, turn: 0.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final fill = t.clamp(0.0, 1.0);
    final radius = 5 + 6.5 * t;
    final shape = _shapes[index % _shapes.length];
    final path = Path();
    for (var i = 0; i <= 90; i++) {
      final a = i / 90 * 2 * math.pi;
      final r =
          radius *
          (1 + shape.depth * fill * math.cos(shape.lobes * (a - shape.turn)));
      final point = center + Offset(math.cos(a), math.sin(a)) * r;
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      path..close(),
      Paint()..color = Color.lerp(emptyColor, color, fill)!,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.t != t || old.color != color || old.emptyColor != emptyColor;
}
