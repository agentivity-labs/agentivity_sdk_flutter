import 'dart:convert';

import 'package:flutter/material.dart';

/// The picture of an agent, a team or a workflow that has neither portrait nor icon: a symmetric 5×5 grid of square pixels, drawn
/// from its id. The same id always gives the same picture, in the Studio, the Desk and every app; nothing is uploaded or kept.
class AgUiPixelPicture extends StatelessWidget {
  const AgUiPixelPicture({super.key, required this.seed, this.size = 32, this.shape = AgUiPixelShape.rounded});

  /// What the picture is drawn from: the id of what it shows (stable, unlike a name).
  final String seed;
  final double size;
  final AgUiPixelShape shape;

  /// The colors of the pictures: one per id, readable on the light and the dark theme alike.
  static const List<Color> palette = [
    Color(0xFF7C5CFA), // violet
    Color(0xFF5468F0), // indigo
    Color(0xFF2FB98A), // mint
    Color(0xFF1FA2B5), // teal
    Color(0xFFE0567E), // rose
    Color(0xFFE09A2B), // amber
    Color(0xFF3B9BEA), // sky
    Color(0xFFB357D6), // plum
  ];

  /// Which of the 25 cells are on (row by row), and the color: the left half and the middle column come from the id, the right
  /// half mirrors the left. Never empty: a grid with no cell on gets its middle.
  static (List<bool> cells, Color color) drawingOf(String seed) {
    var hash = 0x811C9DC5;
    for (final byte in utf8.encode(seed)) {
      hash = ((hash ^ byte) * 0x01000193) & 0xFFFFFFFF;
    }
    final cells = List<bool>.filled(25, false);
    for (var row = 0; row < 5; row++) {
      for (var column = 0; column < 3; column++) {
        final on = (hash >> (row * 3 + column)) & 1 == 1;
        cells[row * 5 + column] = on;
        cells[row * 5 + (4 - column)] = on;
      }
    }
    if (!cells.contains(true)) cells[12] = true;
    return (cells, palette[(hash >> 16) % palette.length]);
  }

  @override
  Widget build(BuildContext context) {
    final (cells, color) = drawingOf(seed);
    final pixels = Padding(
      padding: EdgeInsets.all(size * (shape == AgUiPixelShape.bare ? 0 : 0.18)),
      child: CustomPaint(painter: _PixelsPainter(cells, color)),
    );
    return SizedBox.square(
      dimension: size,
      child: shape == AgUiPixelShape.bare
          ? pixels
          : DecoratedBox(
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                shape: shape == AgUiPixelShape.circle ? BoxShape.circle : BoxShape.rectangle,
                borderRadius: shape == AgUiPixelShape.rounded ? BorderRadius.circular(size * 0.28) : null,
              ),
              child: pixels,
            ),
    );
  }
}

/// The ground of an [AgUiPixelPicture]: a rounded square, a circle, or none (the pixels alone, inside a shape of the caller's).
enum AgUiPixelShape { rounded, circle, bare }

class _PixelsPainter extends CustomPainter {
  const _PixelsPainter(this.cells, this.color);

  final List<bool> cells;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 5;
    final paint = Paint()..color = color;
    for (var i = 0; i < 25; i++) {
      if (cells[i]) canvas.drawRect(Rect.fromLTWH((i % 5) * cell, (i ~/ 5) * cell, cell + 0.4, cell + 0.4), paint);
    }
  }

  @override
  bool shouldRepaint(_PixelsPainter old) => old.color != color || !_same(old.cells, cells);

  static bool _same(List<bool> a, List<bool> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
