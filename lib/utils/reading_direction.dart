import 'dart:ui';

import 'package:intl/intl.dart' show Bidi;

/// The direction in which [text] is read: that of most of its words, whatever
/// the language of the app is.
///
/// Fields and results have to agree about it, or a text would change its side
/// on the way from one to the other.
TextDirection readingDirectionOf(String text) =>
    Bidi.detectRtlDirectionality(text) ? TextDirection.rtl : TextDirection.ltr;

/// The [text] with invisible marks around it, for a line in another language.
///
/// Without them a sign at the start or the end of a Latin name, such as the @
/// of `@cf/llama`, stands at the wrong end in a right-to-left line.
String isolated(String text) => '\u2068$text\u2069';

/// The [text] for a line that runs in [direction], with these marks only when
/// it is read the other way.
String isolatedIn(TextDirection direction, String text) =>
    readingDirectionOf(text) == direction ? text : isolated(text);
