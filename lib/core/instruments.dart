import 'package:material_ui/material_ui.dart';

import '../domain/chord.dart';
import '../domain/guitar_voicings.dart';
import '../domain/music.dart';
import '../domain/piano_voicings.dart';
import '../domain/raga.dart';
import 'theme.dart';

Color _onColor(Color c) => c.computeLuminance() > 0.62 ? const Color(0xFF1E1B17) : Colors.white;

/// Vertical chord diagram for a guitar-style voicing: strings left→right from
/// lowest to highest, a thick nut for open shapes, coloured dots with note
/// names and a ring around the root.
class GuitarChordDiagram extends StatelessWidget {
  const GuitarChordDiagram({super.key, required this.voicing, required this.openMidi});

  final GuitarVoicing voicing;
  final List<int> openMidi;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final rows = voicing.rowCount;
    final topPad = voicing.baseFret == 0 ? 34.0 : 22.0;
    final height = topPad + rows * 42.0 + 10;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _GuitarChordPainter(
          voicing: voicing,
          openMidi: openMidi,
          palette: p,
          rows: rows,
          topPad: topPad,
        ),
      ),
    );
  }
}

class _GuitarChordPainter extends CustomPainter {
  _GuitarChordPainter({
    required this.voicing,
    required this.openMidi,
    required this.palette,
    required this.rows,
    required this.topPad,
  });

  final GuitarVoicing voicing;
  final List<int> openMidi;
  final Palette palette;
  final int rows;
  final double topPad;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final n = openMidi.length;
    if (n < 2) return;
    const left = 30.0;
    const right = 10.0;
    final gap = (size.width - left - right) / (n - 1);
    const rowH = 42.0;
    final gridTop = topPad;
    final base = voicing.baseFret;
    double x(int i) => left + i * gap;

    // Fret wires, with the thick nut for open shapes.
    for (var r = 0; r <= rows; r++) {
      final y = gridTop + r * rowH;
      final isNut = r == 0 && base == 0;
      final paint = Paint()
        ..color = isNut ? p.ink : p.line
        ..strokeWidth = isNut ? 5.0 : 1.3
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(left - 6, y), Offset(x(n - 1) + 6, y), paint);
    }
    if (base > 0) {
      final tp = TextPainter(
        text: TextSpan(
          text: '$base',
          style: TextStyle(fontFamily: AppText.sansFamily, fontSize: 11, fontWeight: FontWeight.w700, color: p.inkSoft),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(4, gridTop + rowH / 2 - tp.height / 2));
    }

    // Strings.
    for (var i = 0; i < n; i++) {
      final paint = Paint()
        ..color = p.ink.withValues(alpha: i == 0 ? 0.55 : 0.28)
        ..strokeWidth = i == 0 ? 1.9 : 1.2;
      canvas.drawLine(Offset(x(i), gridTop), Offset(x(i), gridTop + rows * rowH), paint);
    }

    // Markers, open notes and fretted dots.
    TextStyle dotText(Color c) => TextStyle(
          fontFamily: AppText.sansFamily,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: c,
          height: 1.0,
        );
    for (var i = 0; i < n; i++) {
      final f = voicing.frets[i];
      final cx = x(i);
      if (f == null) {
        final paint = Paint()
          ..color = p.inkFaint
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        const s = 4.5;
        final cy = gridTop - 15;
        canvas.drawLine(Offset(cx - s, cy - s), Offset(cx + s, cy + s), paint);
        canvas.drawLine(Offset(cx - s, cy + s), Offset(cx + s, cy - s), paint);
        continue;
      }
      final pc = (openMidi[i] + f) % 12;
      final color = Color(colorForPitchClass(pc));
      final isRoot = pc == voicing.rootPc;
      if (f == 0) {
        final cy = gridTop - 16;
        canvas.drawCircle(Offset(cx, cy), 11.5, Paint()..color = color);
        if (isRoot) {
          canvas.drawCircle(
            Offset(cx, cy),
            13.8,
            Paint()
              ..color = p.ink
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8,
          );
        }
        final tp = TextPainter(
          text: TextSpan(text: noteName(pc), style: dotText(_onColor(color))),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
      } else {
        final row = base == 0 ? f - 1 : f - base;
        final cy = gridTop + (row + 0.5) * rowH;
        canvas.drawCircle(Offset(cx, cy), 14.5, Paint()..color = color);
        if (isRoot) {
          canvas.drawCircle(
            Offset(cx, cy),
            16.8,
            Paint()
              ..color = p.ink
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.1,
          );
        }
        final tp = TextPainter(
          text: TextSpan(text: noteName(pc), style: dotText(_onColor(color))),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GuitarChordPainter old) =>
      old.voicing != voicing || old.openMidi != openMidi || old.palette != palette;
}

/// Full-neck map: every scale note on the tuned instrument, across frets
/// 0..[maxFret]. Low string at the bottom, frets running left to right.
class FretboardMap extends StatelessWidget {
  const FretboardMap({
    super.key,
    required this.openMidi,
    required this.keyPc,
    required this.scaleOffsets,
    this.maxFret = 14,
  });

  final List<int> openMidi;
  final int keyPc;
  final List<int> scaleOffsets;
  final int maxFret;

  static const double fretWidth = 46;
  static const double gutter = 54;
  static const double stringGap = 34;

  static double heightFor(int strings) => 30 + (strings - 1) * stringGap + 40;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final width = gutter + maxFret * fretWidth + 18;
    final height = heightFor(openMidi.length);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _FretboardMapPainter(
            openMidi: openMidi,
            keyPc: keyPc,
            scaleOffsets: scaleOffsets,
            maxFret: maxFret,
            palette: p,
          ),
        ),
      ),
    );
  }
}

class _FretboardMapPainter extends CustomPainter {
  _FretboardMapPainter({
    required this.openMidi,
    required this.keyPc,
    required this.scaleOffsets,
    required this.maxFret,
    required this.palette,
  });

  final List<int> openMidi;
  final int keyPc;
  final List<int> scaleOffsets;
  final int maxFret;
  final Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final n = openMidi.length;
    const top = 18.0;
    const gap = FretboardMap.stringGap;
    final gridBottom = top + (n - 1) * gap;
    const nutX = FretboardMap.gutter;
    const fw = FretboardMap.fretWidth;
    const openX = 34.0;
    double yFor(int i) => top + (n - 1 - i) * gap;
    double xFor(int fret) => fret == 0 ? openX : nutX + (fret - 0.5) * fw;

    // Strings.
    for (var i = 0; i < n; i++) {
      final y = yFor(i);
      canvas.drawLine(
        Offset(4, y),
        Offset(size.width - 6, y),
        Paint()
          ..color = p.ink.withValues(alpha: i == 0 ? 0.5 : 0.24)
          ..strokeWidth = i == 0 ? 1.8 : 1.1,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: noteName(openMidi[i] % 12),
          style: TextStyle(fontFamily: AppText.sansFamily, fontSize: 10.5, fontWeight: FontWeight.w800, color: p.inkSoft),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(9 - tp.width / 2, y - tp.height / 2));
    }

    // Fret wires and inlay markers.
    for (var f = 0; f <= maxFret; f++) {
      final x = nutX + f * fw;
      final isNut = f == 0;
      canvas.drawLine(
        Offset(x, top - 12),
        Offset(x, gridBottom + 12),
        Paint()
          ..color = isNut ? p.ink : p.line
          ..strokeWidth = isNut ? 4.0 : 1.2,
      );
      if (f >= 1) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$f',
            style: TextStyle(
              fontFamily: AppText.sansFamily,
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: p.inkFaint,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x - tp.width / 2, gridBottom + 18));
      }
    }
    for (final f in [3, 5, 7, 9, 15]) {
      if (f > maxFret) continue;
      canvas.drawCircle(Offset(nutX + (f - 0.5) * fw, (top + gridBottom) / 2), 4.5, Paint()..color = p.line);
    }
    if (12 <= maxFret) {
      const cx = nutX + 11.5 * fw;
      final cy = (top + gridBottom) / 2;
      canvas.drawCircle(Offset(cx, cy - 12), 4.0, Paint()..color = p.line);
      canvas.drawCircle(Offset(cx, cy + 12), 4.0, Paint()..color = p.line);
    }

    // Scale notes.
    final offsets = scaleOffsets.toSet();
    for (var i = 0; i < n; i++) {
      for (var f = 0; f <= maxFret; f++) {
        final midi = openMidi[i] + f;
        final pc = midi % 12;
        final off = ((pc - keyPc) % 12 + 12) % 12;
        if (!offsets.contains(off)) continue;
        final color = Color(colorForPitchClass(pc));
        final c = Offset(xFor(f), yFor(i));
        final r = f == 0 ? 12.0 : 14.0;
        canvas.drawCircle(c, r, Paint()..color = color);
        if (off == 0) {
          canvas.drawCircle(
            c,
            r + 2.2,
            Paint()
              ..color = p.ink
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.0,
          );
        }
        final tp = TextPainter(
          text: TextSpan(
            text: noteName(pc),
            style: TextStyle(
              fontFamily: AppText.sansFamily,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: _onColor(color),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(c.dx - tp.width / 2, c.dy - tp.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FretboardMapPainter old) =>
      old.openMidi != openMidi || old.keyPc != keyPc || old.scaleOffsets != scaleOffsets || old.palette != palette;
}

/// Label shown on a highlighted piano key: interval/swara above, note below.
class PianoHighlight {
  const PianoHighlight({required this.top, required this.bottom, required this.color, this.isRoot = false});
  final String top;
  final String bottom;
  final Color color;
  final bool isRoot;
}

/// Horizontal piano keyboard with highlighted keys and auto-centring scroll.
class PianoKeyboard extends StatefulWidget {
  const PianoKeyboard({
    super.key,
    required this.lowMidi,
    required this.highMidi,
    required this.highlights,
    this.whiteKeyWidth = 46,
    this.height = 188,
    this.centerMidi,
  });

  /// C note (multiple of 12) to start from.
  final int lowMidi;

  /// Exclusive end, also a multiple of 12.
  final int highMidi;
  final Map<int, PianoHighlight> highlights;
  final double whiteKeyWidth;
  final double height;

  /// Optional note to place near the middle of the viewport on first show.
  final int? centerMidi;

  static bool isWhite(int midi) => const {0, 2, 4, 5, 7, 9, 11}.contains(midi % 12);

  static int whiteCount(int lowMidi, int highMidi) {
    var c = 0;
    for (var m = lowMidi; m < highMidi; m++) {
      if (isWhite(m)) c++;
    }
    return c;
  }

  /// A sensible two-to-three octave window around a set of MIDI notes.
  static ({int low, int high}) windowFor(Iterable<int> midis) {
    if (midis.isEmpty) return (low: 48, high: 72);
    final lo = midis.reduce((a, b) => a < b ? a : b);
    final hi = midis.reduce((a, b) => a > b ? a : b);
    var low = (lo ~/ 12 - 1) * 12;
    var high = (hi ~/ 12 + 1) * 12;
    if (low < 24) low = 24;
    if (high > 108) high = 108;
    while (high - low > 36) {
      high -= 12;
      if ((hi ~/ 12) * 12 >= high) low += 12;
    }
    if (high <= low) high = low + 36;
    return (low: low, high: high);
  }

  @override
  State<PianoKeyboard> createState() => _PianoKeyboardState();
}

class _PianoKeyboardState extends State<PianoKeyboard> {
  ScrollController? _controller;

  double _initialOffset() {
    final firstHighlight = widget.highlights.keys.where((m) => m >= widget.lowMidi && m < widget.highMidi).fold<int>(
          widget.highMidi,
          (a, b) => b < a ? b : a,
        );
    var anchor = firstHighlight == widget.highMidi ? widget.lowMidi : firstHighlight;
    final center = widget.centerMidi;
    if (center != null && center >= widget.lowMidi && center < widget.highMidi) anchor = center;
    var whitesBefore = 0;
    for (var m = widget.lowMidi; m < anchor; m++) {
      if (PianoKeyboard.isWhite(m)) whitesBefore++;
    }
    final totalW = PianoKeyboard.whiteCount(widget.lowMidi, widget.highMidi) * widget.whiteKeyWidth;
    final viewport = MediaQuery.sizeOf(context).width - 60;
    final target = whitesBefore * widget.whiteKeyWidth - viewport * (widget.centerMidi != null ? 0.5 : 0.35);
    final maxOffset = (totalW - viewport) < 0 ? 0.0 : totalW - viewport;
    return target.clamp(0.0, maxOffset).toDouble();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= ScrollController(initialScrollOffset: _initialOffset());
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final whites = PianoKeyboard.whiteCount(widget.lowMidi, widget.highMidi);
    final width = whites * widget.whiteKeyWidth;
    return SingleChildScrollView(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: width,
        height: widget.height,
        child: CustomPaint(
          painter: _PianoPainter(
            lowMidi: widget.lowMidi,
            highMidi: widget.highMidi,
            highlights: widget.highlights,
            keyWidth: widget.whiteKeyWidth,
            palette: p,
          ),
        ),
      ),
    );
  }
}

class _PianoPainter extends CustomPainter {
  _PianoPainter({
    required this.lowMidi,
    required this.highMidi,
    required this.highlights,
    required this.keyWidth,
    required this.palette,
  });

  final int lowMidi;
  final int highMidi;
  final Map<int, PianoHighlight> highlights;
  final double keyWidth;
  final Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final height = size.height;

    // White keys first.
    var whiteIndex = 0;
    for (var m = lowMidi; m < highMidi; m++) {
      if (!PianoKeyboard.isWhite(m)) continue;
      final rect = Rect.fromLTWH(whiteIndex * keyWidth + 0.7, 0, keyWidth - 1.4, height);
      final rr = RRect.fromRectAndCorners(
        rect,
        bottomLeft: const Radius.circular(5),
        bottomRight: const Radius.circular(5),
      );
      final hl = highlights[m];
      canvas.drawRRect(rr, Paint()..color = hl?.color ?? p.surface);
      canvas.drawRRect(
        rr,
        Paint()
          ..color = (hl != null && hl.isRoot) ? p.ink : p.line
          ..style = PaintingStyle.stroke
          ..strokeWidth = (hl != null && hl.isRoot) ? 2.2 : 1.0,
      );
      if (hl != null) {
        final fg = _onColor(hl.color);
        _paintLabel(canvas, hl.top, Offset(whiteIndex * keyWidth + keyWidth / 2, height - 34), fg, 12, FontWeight.w800);
        _paintLabel(canvas, hl.bottom, Offset(whiteIndex * keyWidth + keyWidth / 2, height - 17), fg.withValues(alpha: 0.85), 10, FontWeight.w700);
      }
      whiteIndex++;
    }

    // Black keys.
    const blackAfter = {1: 0, 3: 2, 6: 5, 8: 7, 10: 9};
    final bw = keyWidth * 0.6;
    final bh = height * 0.62;
    for (var m = lowMidi; m < highMidi; m++) {
      final pc = ((m % 12) + 12) % 12;
      final before = blackAfter[pc];
      if (before == null) continue;
      // count white keys before this black key within the window
      var whitesBefore = 0;
      for (var k = lowMidi; k < m; k++) {
        if (PianoKeyboard.isWhite(k)) whitesBefore++;
      }
      if (whitesBefore == 0 || whitesBefore >= whiteIndex) continue;
      final cx = whitesBefore * keyWidth;
      final rect = Rect.fromLTWH(cx - bw / 2, 0, bw, bh);
      final rr = RRect.fromRectAndCorners(
        rect,
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      );
      final hl = highlights[m];
      canvas.drawRRect(rr, Paint()..color = hl?.color ?? (p.isDark ? const Color(0xFF090807) : p.ink));
      canvas.drawRRect(
        rr,
        Paint()
          ..color = (hl != null && hl.isRoot) ? p.ink : p.line
          ..style = PaintingStyle.stroke
          ..strokeWidth = (hl != null && hl.isRoot) ? 2.0 : 0.8,
      );
      if (hl != null) {
        final fg = _onColor(hl.color);
        _paintLabel(canvas, hl.top, Offset(cx, bh - 30), fg, 10, FontWeight.w800);
        _paintLabel(canvas, hl.bottom, Offset(cx, bh - 17), fg.withValues(alpha: 0.85), 9, FontWeight.w700);
      }
    }
  }

  void _paintLabel(Canvas canvas, String text, Offset center, Color color, double size, FontWeight weight) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: AppText.sansFamily, fontSize: size, fontWeight: weight, color: color, height: 1.0),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _PianoPainter old) =>
      old.lowMidi != lowMidi || old.highMidi != highMidi || old.highlights != highlights || old.palette != palette;
}

/// Builds keyboard highlights for a raga's scale in a key, across [lowMidi]..[highMidi].
Map<int, PianoHighlight> scaleHighlights({
  required Raga raga,
  required int keyPc,
  required int lowMidi,
  required int highMidi,
}) {
  final out = <int, PianoHighlight>{};
  for (var m = lowMidi; m < highMidi; m++) {
    final pc = ((m % 12) + 12) % 12;
    final off = ((pc - keyPc) % 12 + 12) % 12;
    if (!raga.scaleMask[off]) continue;
    final isRoot = off == 0;
    out[m] = PianoHighlight(
      top: swaraNameForOffset(raga, off),
      bottom: noteName(pc),
      color: Color(colorForPitchClass(pc)),
      isRoot: isRoot,
    );
  }
  return out;
}

/// The raga's own swara name (S, R2, G3 ...) for a semitone offset from Sa.
String swaraNameForOffset(Raga raga, int offset) {
  if (offset == 0) return 'S';
  for (final s in [...raga.arohana, ...raga.avarohana]) {
    if (s.semitone == offset) return s.token.replaceAll("'", '');
  }
  return const ['S', 'R1', 'R2', 'R3', 'G3', 'M1', 'M2', 'P', 'D1', 'D2', 'D3', 'N3'][offset % 12];
}

/// Builds keyboard highlights for a piano voicing.
Map<int, PianoHighlight> voicingHighlights(PianoVoicing voicing, Chord chord) {
  return {
    for (final n in voicing.notes)
      n.midi: PianoHighlight(
        top: n.degree,
        bottom: noteName(n.pitchClass),
        color: Color(colorForPitchClass(n.pitchClass)),
        isRoot: n.degree == 'R',
      ),
  };
}
