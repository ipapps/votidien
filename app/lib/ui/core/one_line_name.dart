import 'package:flutter/widgets.dart';

/// A candidate's name, always on one line: a long one shrinks a little
/// instead of breaking in two. The line keeps its full height, so two names
/// side by side stay level, however long each is.
class OneLineName extends StatelessWidget {
  const OneLineName(
    this.name, {
    required this.style,
    this.alignment = AlignmentDirectional.centerStart,
    super.key,
  });

  final String name;
  final TextStyle style;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: name,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final height = painter.height;
    painter.dispose();
    return SizedBox(
      height: height,
      child: Align(
        alignment: alignment,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(name, maxLines: 1, softWrap: false, style: style),
        ),
      ),
    );
  }
}

/// The line height of a name in two lines, so the two read as one block.
const _twoLineHeight = 1.15;

/// The first name on top, the family name below: « François » over
/// « Asselineau ». Each keeps to its own line, so a name never takes a third.
/// A screen reader hears the whole name at once.
class TwoLineName extends StatelessWidget {
  const TwoLineName(
    this.name, {
    required this.style,
    this.alignment = AlignmentDirectional.centerStart,
    super.key,
  });

  final String name;
  final TextStyle style;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final (first, family) = splitName(name);
    final lines = style.copyWith(height: _twoLineHeight);
    return Semantics(
      label: name,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OneLineName(first, style: lines, alignment: alignment),
            if (family != null)
              OneLineName(family, style: lines, alignment: alignment),
          ],
        ),
      ),
    );
  }
}

/// « François Asselineau » gives « François » and « Asselineau », and the
/// family name keeps its particle: « de Villepin ». A single word has no
/// second line.
(String, String?) splitName(String name) {
  final trimmed = name.trim();
  final space = trimmed.indexOf(' ');
  if (space < 0) return (trimmed, null);
  return (trimmed.substring(0, space), trimmed.substring(space + 1).trim());
}
