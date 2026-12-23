import 'dart:ui';

import 'package:intl/intl.dart' show Bidi;

/// The direction in which [text] is read: that of most of its words, whatever
/// the language of the app is.
///
/// Fields and results have to agree about it, or a text would change its side
/// on the way from one to the other.
TextDirection readingDirectionOf(String text) =>
    Bidi.detectRtlDirectionality(text) ? TextDirection.rtl : TextDirection.ltr;
