// A QR code, drawn dark on light whatever the theme: a camera reads no other.

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

class Code extends StatefulWidget {
  const Code(this.text, {super.key, required this.label});

  final String text;

  /// What is said of it to whoever does not see it: never what it holds.
  final String label;

  @override
  State<Code> createState() => _CodeState();
}

class _CodeState extends State<Code> {
  late QrImage _image = squaresOf(widget.text);

  @override
  void didUpdateWidget(Code old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _image = squaresOf(widget.text);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    image: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: AspectRatio(
        aspectRatio: 1,
        child: CustomPaint(painter: _Squares(_image)),
      ),
    ),
  );
}

QrImage squaresOf(String text) => QrImage(
  QrCode(
    payload: QrPayload.fromString(text),
    errorCorrectLevel: QrErrorCorrectLevel.low,
  ),
);

class _Squares extends CustomPainter {
  _Squares(this.image);
  final QrImage image;

  /// The light edge a camera finds the code by, in squares.
  static const _edge = 4;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final count = image.moduleCount;
    final side = size.width / (count + 2 * _edge);
    final dark = Path();
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (image.isDark(row, col)) {
          dark.addRect(
            Rect.fromLTWH(
              (col + _edge) * side,
              (row + _edge) * side,
              side,
              side,
            ),
          );
        }
      }
    }
    // Squares side by side: smoothed, there would be light lines between them.
    canvas.drawPath(
      dark,
      Paint()
        ..color = Colors.black
        ..isAntiAlias = false,
    );
  }

  @override
  bool shouldRepaint(_Squares old) => old.image != image;
}
