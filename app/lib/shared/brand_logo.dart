import 'package:flutter/material.dart';

import 'brand_paths.dart';

/// Open Campus brand marks: [BrandIcon] is the icon alone, [BrandLogo] the
/// lockup of icon and wordmark.
///
/// The marks carry their own blue and orange, and the wordmark is dark, so they
/// are only ever placed on neutral surfaces, never on an orange or blue fill.
class BrandIcon extends StatelessWidget {
  /// Height in logical pixels; the width keeps the aspect ratio.
  final double size;
  const BrandIcon({super.key, this.size = 88});

  @override
  Widget build(BuildContext context) =>
      _BrandMark(_iconPicture, height: size, viewBox: const Size(158.87, 167.64));
}

class BrandLogo extends StatelessWidget {
  final double height;
  const BrandLogo({super.key, this.height = 56});

  @override
  Widget build(BuildContext context) =>
      _BrandMark(_logoPicture, height: height, viewBox: const Size(333.84, 167.64));
}

typedef _Picture = List<(Paint, Path)>;

// Parsed on first use, then shared by every instance.
final _Picture _iconPicture = _parse(brandIconPaths);
final _Picture _logoPicture = _parse(brandLogoPaths);

_Picture _parse(List<(Color, String)> source) => [
      for (final (color, data) in source)
        (Paint()..color = color, parseBrandPath(data)),
    ];

/// Reads the normalised path format written in brand_paths.dart.
@visibleForTesting
Path parseBrandPath(String data) {
  final path = Path();
  final tokens = data.split(' ');
  var i = 0;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    switch (tokens[i++]) {
      case 'M':
        path.moveTo(next(), next());
      case 'L':
        path.lineTo(next(), next());
      case 'C':
        path.cubicTo(next(), next(), next(), next(), next(), next());
      case 'Q':
        path.quadraticBezierTo(next(), next(), next(), next());
      case 'Z':
        path.close();
      case final op:
        throw FormatException('Unknown path command', op);
    }
  }
  return path;
}

class _BrandMark extends StatelessWidget {
  final _Picture picture;
  final double height;
  final Size viewBox;
  const _BrandMark(this.picture, {required this.height, required this.viewBox});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Open Campus',
        image: true,
        child: CustomPaint(
          size: Size(height * viewBox.aspectRatio, height),
          painter: _BrandPainter(picture, viewBox),
        ),
      );
}

class _BrandPainter extends CustomPainter {
  final _Picture picture;
  final Size viewBox;
  const _BrandPainter(this.picture, this.viewBox);

  @override
  void paint(Canvas canvas, Size size) {
    // Uniform scale, so a tight parent shrinks the mark instead of distorting it.
    final fitted = applyBoxFit(BoxFit.contain, viewBox, size).destination;
    final offset = Alignment.center.inscribe(fitted, Offset.zero & size).topLeft;
    canvas
      ..translate(offset.dx, offset.dy)
      ..scale(fitted.width / viewBox.width);
    for (final (paint, path) in picture) {
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_BrandPainter old) => old.picture != picture;
}
