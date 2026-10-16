import 'package:flutter/material.dart';

/// The label of a Material chip, whole in every font.
///
/// A chip measures its label once ("dry") and then lays it out no taller
/// than that. In the web build, Korean (and Japanese and Chinese) letters
/// come from a fallback font whose line comes out taller in the real layout
/// than in that measurement, and a [Text] clips what does not fit its box,
/// so the bottom of the letters was cut off. A forced strut gives the line
/// one fixed height in both passes, from the chip's own label style, and
/// nothing is clipped.
class ChipLabel extends StatelessWidget {
  const ChipLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      strutStyle: StrutStyle.fromTextStyle(style, height: 1.35, forceStrutHeight: true),
    );
  }
}
