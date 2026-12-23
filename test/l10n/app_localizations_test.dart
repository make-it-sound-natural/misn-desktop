import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';

void main() {
  // For each language the numbers that need different forms of the word.
  const minutes = {
    'en': {1: '1 minute ago', 2: '2 minutes ago', 21: '21 minutes ago'},
    'ru': {
      1: '1 минуту назад',
      3: '3 минуты назад',
      5: '5 минут назад',
      11: '11 минут назад',
      21: '21 минуту назад',
      22: '22 минуты назад',
    },
    'de': {1: 'vor 1 Minute', 2: 'vor 2 Minuten'},
    'es': {1: 'hace 1 minuto', 2: 'hace 2 minutos'},
    'fr': {1: 'il y a 1 minute', 2: 'il y a 2 minutes'},
    'pt': {1: 'há 1 minuto', 2: 'há 2 minutos'},
    'ar': {
      1: 'منذ دقيقة واحدة',
      2: 'منذ دقيقتين',
      5: 'منذ 5 دقائق',
      15: 'منذ 15 دقيقة',
    },
    'ja': {1: '1分前', 5: '5分前'},
    'zh': {1: '1 分钟前', 5: '5 分钟前'},
  };
  const hours = {
    'en': {1: '1 hour ago', 2: '2 hours ago'},
    'ru': {1: '1 час назад', 3: '3 часа назад', 5: '5 часов назад'},
    'de': {1: 'vor 1 Stunde', 2: 'vor 2 Stunden'},
    'es': {1: 'hace 1 hora', 2: 'hace 2 horas'},
    'fr': {1: 'il y a 1 heure', 2: 'il y a 2 heures'},
    'pt': {1: 'há 1 hora', 2: 'há 2 horas'},
    'ar': {1: 'منذ ساعة واحدة', 2: 'منذ ساعتين', 5: 'منذ 5 ساعات'},
    'ja': {1: '1時間前'},
    'zh': {1: '1 小时前'},
  };
  const days = {
    'en': {1: '1 day ago', 2: '2 days ago'},
    'ru': {1: '1 день назад', 3: '3 дня назад', 30: '30 дней назад'},
    'de': {1: 'vor 1 Tag', 2: 'vor 2 Tagen'},
    'es': {1: 'hace 1 día', 2: 'hace 2 días'},
    'fr': {1: 'il y a 1 jour', 2: 'il y a 2 jours'},
    'pt': {1: 'há 1 dia', 2: 'há 2 dias'},
    'ar': {
      1: 'منذ يوم واحد',
      2: 'منذ يومين',
      5: 'منذ 5 أيام',
      15: 'منذ 15 يومًا',
    },
    'ja': {1: '1日前'},
    'zh': {1: '1 天前'},
  };
  const edits = {
    'en': {0: 'No edits', 1: '1 edit', 4: '4 edits'},
    'ru': {
      0: 'Без правок',
      1: '1 правка',
      2: '2 правки',
      5: '5 правок',
      12: '12 правок',
      21: '21 правка',
    },
    'de': {0: 'Keine Änderungen', 1: '1 Änderung', 2: '2 Änderungen'},
    'es': {0: 'Sin cambios', 1: '1 cambio', 2: '2 cambios'},
    'fr': {0: 'Aucune retouche', 1: '1 retouche', 2: '2 retouches'},
    'pt': {0: 'Sem alterações', 1: '1 alteração', 2: '2 alterações'},
    'ar': {
      0: 'بلا تعديلات',
      1: 'تعديل واحد',
      2: 'تعديلان',
      5: '5 تعديلات',
      15: '15 تعديلًا',
      100: '100 تعديل',
    },
    'ja': {0: '変更なし', 3: '3か所を変更'},
    'zh': {0: '无修改', 3: '3 处修改'},
  };

  for (final locale in AppLocalizations.supportedLocales) {
    final language = locale.languageCode;
    final l10n = lookupAppLocalizations(locale);

    group('texts in "$language"', () {
      test('count the time since the last check for updates', () {
        minutes[language]!.forEach((count, text) {
          expect(l10n.lastCheckedMinutesAgo(count), endsWith(text));
        });
        hours[language]!.forEach((count, text) {
          expect(l10n.lastCheckedHoursAgo(count), endsWith(text));
        });
        days[language]!.forEach((count, text) {
          expect(l10n.lastCheckedDaysAgo(count), endsWith(text));
        });
      });

      test('count the edits of a style', () {
        edits[language]!.forEach((count, text) {
          expect(l10n.editsCount(count), text);
        });
      });
    });
  }

  test('Russian and German put a comma right behind the key caps', () {
    for (final language in ['ru', 'de']) {
      final l10n = lookupAppLocalizations(Locale(language));
      expect(l10n.emptyPrimerRewriteTail, startsWith(', '));
      expect(l10n.contextShortcutHintReplace, startsWith(', '));
      expect(l10n.contextShortcutHintAppend, startsWith(', '));
    }
  });
}
