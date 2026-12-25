import 'package:material_ui/material_ui.dart';

import '../domain/swara.dart';
import 'theme.dart';

/// "RagaLens" wordmark: Raga in ink, Lens in gold.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.size = 25});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final style = AppText.display(context, size: size, weight: FontWeight.w600, letterSpacing: 0.3);
    return Semantics(
      label: 'RagaLens',
      header: true,
      child: ExcludeSemantics(
        child: Text.rich(
          TextSpan(
            style: style,
            children: [
              TextSpan(text: 'Raga', style: TextStyle(color: p.ink)),
              TextSpan(text: 'Lens', style: TextStyle(color: p.gold)),
            ],
          ),
          maxLines: 1,
        ),
      ),
    );
  }
}

/// A small round icon button used in the top bars.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.size = 42,
    this.filled = false,
    this.background,
    this.foreground,
    this.iconSize,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final bool filled;
  final Color? background;
  final Color? foreground;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final bg = background ?? (filled ? p.gold : p.surface);
    final fg = foreground ?? (filled ? (p.isDark ? const Color(0xFF1A1408) : Colors.white) : p.ink);
    final button = Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: bg,
        shape: CircleBorder(side: filled ? BorderSide.none : BorderSide(color: p.line, width: 1)),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, size: iconSize ?? size * 0.48, color: fg),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// "DIATONIC CHORDS" style section label.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.color, this.trailing});

  final String text;
  final Color? color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final label = Text(
      text.toUpperCase(),
      style: AppText.label(context, color: color ?? p.gold),
    );
    if (trailing == null) return label;
    return Row(
      children: [
        Expanded(child: label),
        trailing!,
      ],
    );
  }
}

/// Renders swaras as "S G₃ R₂ M₁ P N₃ S′" with small variant digits.
List<InlineSpan> swaraSpans(
  List<Swara> swaras,
  BuildContext context, {
  double size = 21,
  FontWeight weight = FontWeight.w600,
  Color? color,
  Color? upperColor,
}) {
  final p = Palette.of(context);
  final base = color ?? p.ink;
  final spans = <InlineSpan>[];
  for (var i = 0; i < swaras.length; i++) {
    final s = swaras[i];
    if (i > 0) spans.add(TextSpan(text: ' ', style: TextStyle(fontSize: size * 0.42)));
    if (s == Swara.sUpper) {
      spans.add(TextSpan(
        text: 'S\u2032',
        style: TextStyle(
          fontFamily: AppText.displayFamily,
          fontSize: size,
          fontWeight: weight,
          color: upperColor ?? base,
          height: 1.0,
          letterSpacing: 0,
        ),
      ));
      continue;
    }
    spans.add(TextSpan(
      text: s.letter,
      style: TextStyle(
        fontFamily: AppText.displayFamily,
        fontSize: size,
        fontWeight: weight,
        color: base,
        height: 1.0,
        letterSpacing: 0,
      ),
    ));
    final v = s.semitone == 0 || s == Swara.p ? 0 : _variant(s);
    if (v > 0) {
      spans.add(TextSpan(
        text: '$v',
        style: TextStyle(
          fontFamily: AppText.sansFamily,
          fontSize: size * 0.56,
          fontWeight: FontWeight.w700,
          color: (color ?? p.inkSoft).withValues(alpha: 0.85),
          height: 1.0,
        ),
      ));
    }
  }
  return spans;
}

int _variant(Swara s) {
  final token = s.token;
  if (token.length < 2) return 0;
  return int.tryParse(token.substring(1)) ?? 0;
}

/// Convenience widget for a swara line with size/colour control.
class SwaraLineText extends StatelessWidget {
  const SwaraLineText(
    this.swaras, {
    super.key,
    this.size = 21,
    this.weight = FontWeight.w600,
    this.color,
    this.upperColor,
  });

  final List<Swara> swaras;
  final double size;
  final FontWeight weight;
  final Color? color;
  final Color? upperColor;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: swaraSpans(swaras, context, size: size, weight: weight, color: color, upperColor: upperColor),
      ),
      softWrap: true,
    );
  }
}

/// A soft rounded surface used for cards and sheets.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.radius = 18,
    this.onTap,
    this.border,
    this.width,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;
  final VoidCallback? onTap;
  final BoxBorder? border;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: border == null ? BorderSide.none : const BorderSide(width: 0),
    );
    final content = Padding(padding: padding, child: child);
    return SizedBox(
      width: width,
      child: Material(
        color: color ?? p.surfaceAlt,
        shape: border == null
            ? shape
            : RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: BorderSide(color: p.line)),
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? content
            : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(radius), child: content),
      ),
    );
  }
}

/// Top bar with a centred wordmark and a leading/trailing action.
class TopBar extends StatelessWidget {
  const TopBar({super.key, this.leading, this.trailing, this.title});

  final Widget? leading;
  final Widget? trailing;
  final Widget? title;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          SizedBox(width: 44, child: Align(alignment: Alignment.centerLeft, child: leading)),
          Expanded(
            child: Center(
              child: title ?? const Wordmark(),
            ),
          ),
          SizedBox(width: 44, child: Align(alignment: Alignment.centerRight, child: trailing)),
        ],
      ),
    );
  }
}

/// Bottom sheet container with rounded top corners and a drag handle.
class AppSheet extends StatelessWidget {
  const AppSheet({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 10, 20, 24)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(width: 38, height: 4, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2))),
          Flexible(child: Padding(padding: padding, child: child)),
        ],
      ),
    );
  }
}

/// Filled pill button in the app's accent.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.filled = true,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool filled;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final fg = filled ? (p.isDark ? const Color(0xFF1A1408) : Colors.white) : p.ink;
    final child = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 8)],
          Text(label, style: AppText.sans(context, size: 14.5, weight: FontWeight.w700, color: fg)),
        ],
      ),
    );
    return Material(
      color: filled ? p.gold : p.surface,
      shape: StadiumBorder(side: filled ? BorderSide.none : BorderSide(color: p.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
          child: expanded ? SizedBox(width: double.infinity, child: child) : child,
        ),
      ),
    );
  }
}


/// A small fretboard glyph used wherever Material has no guitar icon.
class GuitarGlyph extends StatelessWidget {
  const GuitarGlyph({super.key, this.size = 18, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _GuitarGlyphPainter(color ?? p.ink)),
    );
  }
}

class _GuitarGlyphPainter extends CustomPainter {
  _GuitarGlyphPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    // Neck: a slim rounded rectangle, tilted slightly like a headstock-up guitar.
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.30, h * 0.06, w * 0.40, h * 0.88),
      Radius.circular(w * 0.12),
    );
    canvas.save();
    canvas.translate(w * 0.5, h * 0.5);
    canvas.rotate(0.32);
    canvas.translate(-w * 0.5, -h * 0.5);
    canvas.drawRRect(rect, stroke);
    // frets
    for (final y in [0.34, 0.52, 0.70]) {
      canvas.drawLine(Offset(w * 0.31, h * y), Offset(w * 0.69, h * y), Paint()
        ..color = color
        ..strokeWidth = w * 0.06
        ..strokeCap = StrokeCap.round);
    }
    // inlay dots at the 3rd and 5th "frets"
    canvas.drawCircle(Offset(w * 0.5, h * 0.43), w * 0.055, fill);
    canvas.drawCircle(Offset(w * 0.5, h * 0.61), w * 0.055, fill);
    // headstock
    canvas.drawCircle(Offset(w * 0.36, h * 0.06), w * 0.075, fill);
    canvas.drawCircle(Offset(w * 0.64, h * 0.06), w * 0.075, fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GuitarGlyphPainter old) => old.color != color;
}

/// Round icon button whose glyph is an arbitrary widget (e.g. [GuitarGlyph]).
class CircleGlyphButton extends StatelessWidget {
  const CircleGlyphButton({
    super.key,
    required this.glyph,
    required this.onTap,
    this.tooltip,
    this.size = 42,
    this.background,
  });

  final Widget glyph;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final button = Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: background ?? p.surface,
        shape: CircleBorder(side: BorderSide(color: p.line, width: 1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(width: size, height: size, child: Center(child: glyph)),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}
