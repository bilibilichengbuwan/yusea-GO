import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'glass.dart';
import 'motion.dart';
import 'shapes.dart';
import 'surfaces.dart';
import 'typography.dart';

/// yusea-GO's restrained liquid-glass layer.
///
/// The material itself is the existing [GlassSurface], so the user switch,
/// high contrast, reduced transparency, and low-end fallbacks all stay in one
/// place. This file adds the product-level rhythm: an 8-point grid, quiet
/// cards, one accent at a time, tabular numerals, and the small motions used
/// by the model, local-model, and WeChat surfaces.
abstract final class YuseaSpace {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const page = 16.0;
  static const cardPadding = 16.0;
  static const sectionGap = 24.0;
}

abstract final class YuseaMotion {
  static const stagger = Duration(milliseconds: 60);
  static const entrance = Duration(milliseconds: 420);
  static const chart = Duration(milliseconds: 900);
  static const number = Duration(milliseconds: 520);
}

class YuseaGlassCard extends StatelessWidget {
  const YuseaGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(YuseaSpace.cardPadding),
    this.onTap,
    this.heroTag,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final card = GlassSurface(
      tier: GlassTier.card,
      borderRadius: AppShape.radiusLg,
      padding: padding,
      onTap: onTap,
      child: child,
    );
    if (heroTag == null) return card;
    return Hero(
      tag: heroTag!,
      flightShuttleBuilder: (_, _, _, _, toContext) =>
          Material(type: MaterialType.transparency, child: toContext.widget),
      child: Material(type: MaterialType.transparency, child: card),
    );
  }
}

class YuseaGlassButton extends StatelessWidget {
  const YuseaGlassButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.primary = false,
    this.busy = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null && !busy;
    final foreground = primary ? scheme.onPrimary : scheme.onSurface;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: foreground))
        else if (icon != null)
          Icon(icon, size: 18, color: foreground),
        if (busy || icon != null) const SizedBox(width: YuseaSpace.xs),
        Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: foreground)),
      ],
    );
    if (primary) {
      return FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: const StadiumBorder(),
        ),
        child: content,
      );
    }
    return GlassSurface(
      tier: GlassTier.pill,
      stadium: true,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onTap: enabled ? onPressed : null,
      child: Opacity(opacity: enabled ? 1 : 0.45, child: content),
    );
  }
}

class YuseaGlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const YuseaGlassAppBar({super.key, required this.title, this.actions = const []});

  final String title;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: GlassSurface(
          tier: GlassTier.chrome,
          stadium: true,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: Text(title, style: Theme.of(context).textTheme.titleMedium, overflow: TextOverflow.ellipsis),
              ),
              ...actions,
            ],
          ),
        ),
      ),
    );
  }
}

class YuseaGlassBottomBar extends StatelessWidget {
  const YuseaGlassBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: GlassSurface(
          tier: GlassTier.chrome,
          borderRadius: AppShape.radiusXl,
          padding: const EdgeInsets.all(8),
          child: child,
        ),
      ),
    );
  }
}

/// Deep-sea wave with a small field of stars. This is yusea-GO's own mark; it
/// intentionally does not reuse the upstream mascot artwork.
class YuseaMark extends StatelessWidget {
  const YuseaMark({super.key, this.size = 48, this.compact = false, this.monoColor});

  final double size;
  final bool compact;
  final Color? monoColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'yusea-GO',
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _YuseaMarkPainter(
            primary: scheme.primary,
            onPrimary: scheme.onPrimary,
            compact: compact,
            monoColor: monoColor,
          ),
        ),
      ),
    );
  }
}

class _YuseaMarkPainter extends CustomPainter {
  const _YuseaMarkPainter({required this.primary, required this.onPrimary, required this.compact, this.monoColor});

  final Color primary;
  final Color onPrimary;
  final bool compact;
  final Color? monoColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = size.shortestSide * 0.30;
    final ink = monoColor ?? onPrimary;
    if (monoColor == null) {
      final deep = Color.lerp(primary, const Color(0xFF062B4D), 0.55)!;
      final sea = Color.lerp(primary, const Color(0xFF0E6E9E), 0.35)!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [sea, deep],
          ).createShader(rect),
      );
    }

    final starPaint = Paint()..color = ink.withValues(alpha: 0.92);
    final stars = <Offset>[
      Offset(size.width * 0.28, size.height * 0.24),
      Offset(size.width * 0.58, size.height * 0.17),
      Offset(size.width * 0.76, size.height * 0.32),
      if (!compact) Offset(size.width * 0.42, size.height * 0.38),
    ];
    for (final (index, star) in stars.indexed) {
      final r = size.shortestSide * (index == 1 ? 0.045 : 0.032);
      canvas.drawCircle(star, r, starPaint);
      canvas.drawLine(
        Offset(star.dx - r * 2.2, star.dy),
        Offset(star.dx + r * 2.2, star.dy),
        Paint()
          ..color = ink.withValues(alpha: 0.28)
          ..strokeWidth = math.max(0.7, r * 0.35),
      );
    }

    final wave = Path()
      ..moveTo(size.width * 0.08, size.height * 0.66)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.48,
        size.width * 0.42,
        size.height * 0.82,
        size.width * 0.62,
        size.height * 0.64,
      )
      ..cubicTo(
        size.width * 0.76,
        size.height * 0.52,
        size.width * 0.86,
        size.height * 0.58,
        size.width * 0.94,
        size.height * 0.52,
      );
    canvas.drawPath(
      wave,
      Paint()
        ..color = ink.withValues(alpha: 0.95)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, size.shortestSide * 0.055)
        ..strokeCap = StrokeCap.round,
    );
    final lower = Path()
      ..moveTo(size.width * 0.10, size.height * 0.79)
      ..cubicTo(
        size.width * 0.30,
        size.height * 0.67,
        size.width * 0.48,
        size.height * 0.91,
        size.width * 0.68,
        size.height * 0.78,
      )
      ..cubicTo(
        size.width * 0.80,
        size.height * 0.70,
        size.width * 0.88,
        size.height * 0.73,
        size.width * 0.94,
        size.height * 0.69,
      );
    canvas.drawPath(
      lower,
      Paint()
        ..color = ink.withValues(alpha: 0.48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, size.shortestSide * 0.038)
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_YuseaMarkPainter old) =>
      old.primary != primary || old.onPrimary != onPrimary || old.compact != compact || old.monoColor != monoColor;
}

/// Fades and rises one item after another at the product's 60 ms cadence.
class YuseaStaggered extends StatelessWidget {
  const YuseaStaggered({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: YuseaMotion.entrance + YuseaMotion.stagger * math.min(index, 10),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, t, child) {
        final start =
            (index * YuseaMotion.stagger.inMilliseconds) /
            (YuseaMotion.entrance.inMilliseconds + index * YuseaMotion.stagger.inMilliseconds);
        final local = ((t - start) / (1 - start)).clamp(0.0, 1.0);
        return Opacity(
          opacity: local,
          child: Transform.translate(offset: Offset(0, 14 * (1 - local)), child: child),
        );
      },
    );
  }
}

class YuseaRollingNumber extends StatelessWidget {
  const YuseaRollingNumber({super.key, required this.value, this.suffix = '', this.style});

  final num value;
  final String suffix;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.headlineMedium;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: AppMotion.reduced(context) ? Duration.zero : YuseaMotion.number,
      curve: Curves.easeOutCubic,
      builder: (context, current, _) =>
          Text('${current.round()}$suffix', style: base == null ? null : AppType.tabular(base)),
    );
  }
}

/// A single purple line drawn from left to right. Used for real usage or
/// download progress history, never as decoration with invented data.
class YuseaLineChart extends StatelessWidget {
  const YuseaLineChart({super.key, required this.values, this.height = 72});

  final List<double> values;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surfaces = DshSurfaces.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.reduced(context) ? Duration.zero : YuseaMotion.chart,
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _YuseaLinePainter(
            values: values,
            progress: progress,
            line: const Color(0xFF7C5CFC),
            fill: const Color(0xFF7C5CFC)
                .withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.18 : 0.10),
            grid: surfaces.card.hairline.withValues(alpha: 0.45),
            dot: scheme.surface,
          ),
        ),
      ),
    );
  }
}

class _YuseaLinePainter extends CustomPainter {
  const _YuseaLinePainter({
    required this.values,
    required this.progress,
    required this.line,
    required this.fill,
    required this.grid,
    required this.dot,
  });

  final List<double> values;
  final double progress;
  final Color line;
  final Color fill;
  final Color grid;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 0.6;
    for (var i = 0; i < 3; i++) {
      final y = size.height * (0.18 + i * 0.32);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    final minValue = values.reduce(math.min);
    final maxValue = values.reduce(math.max);
    final span = math.max(1.0, maxValue - minValue);
    Offset pointAt(int index) {
      final x = size.width * index / (values.length - 1);
      final normalized = (values[index] - minValue) / span;
      return Offset(x, size.height * (0.86 - normalized * 0.68));
    }

    final full = Path()..moveTo(pointAt(0).dx, pointAt(0).dy);
    for (var i = 1; i < values.length; i++) {
      final p = pointAt(i);
      final prev = pointAt(i - 1);
      full.cubicTo((prev.dx + p.dx) / 2, prev.dy, (prev.dx + p.dx) / 2, p.dy, p.dx, p.dy);
    }
    final metrics = full.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final visible = metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0));
    final fillPath = Path.from(visible)
      ..lineTo(size.width * progress.clamp(0.0, 1.0), size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fillPath, Paint()..color = fill);
    canvas.drawPath(
      visible,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final tangent = metric.getTangentForOffset(metric.length * progress.clamp(0.0, 1.0));
    if (tangent != null) {
      canvas.drawCircle(tangent.position, 4.2, Paint()..color = line);
      canvas.drawCircle(tangent.position, 2.0, Paint()..color = dot);
    }
  }

  @override
  bool shouldRepaint(_YuseaLinePainter old) => old.values != values || old.progress != progress || old.line != line;
}

/// Shared-element route for a card that expands into its destination. The
/// source card keeps its layout while the destination card uses the same
/// [Hero] tag, so surrounding content fades instead of jumping.
Route<T> yuseaCardRoute<T>({required WidgetBuilder builder, RouteSettings? settings}) {
  return PageRouteBuilder<T>(
    settings: settings,
    transitionDuration: YuseaMotion.entrance,
    reverseTransitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (context, _, _) => builder(context),
    transitionsBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0.045, 0), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  );
}
