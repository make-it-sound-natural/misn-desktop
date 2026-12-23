import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show Bidi;

/// A name at the start of its place, written in the direction it reads in.
///
/// Most names of models and providers are Latin. In a right-to-left app a sign
/// at their start and the dots of a shortened name would otherwise stand at the
/// wrong end.
class NameText extends StatelessWidget {
  /// Creates a text that shows [name].
  const NameText(this.name, {required this.style, super.key, this.maxLines});

  /// The name.
  final String name;

  /// How it is written.
  final TextStyle style;

  /// After so many lines the name is cut, by default never.
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final isAppRtl = Directionality.of(context) == TextDirection.rtl;
    return Text(
      name,
      style: style,
      textDirection: Bidi.detectRtlDirectionality(name)
          ? TextDirection.rtl
          : TextDirection.ltr,
      textAlign: isAppRtl ? TextAlign.right : TextAlign.left,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}
