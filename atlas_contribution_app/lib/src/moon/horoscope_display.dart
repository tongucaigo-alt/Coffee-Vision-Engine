import 'moon_date_format.dart';

/// Presentation only. The published text and its cached bytes stay untouched.
String horoscopeDisplayText(
  String text, {
  required String day,
  required String sign,
}) {
  final firstLine = RegExp(
    r'^(?:[ \t]*(?:\r\n|\n|\r))*([^\r\n]*)(?:\r\n|\n|\r|$)',
  ).firstMatch(text);
  final date = moonDateFromDay(day);
  if (firstLine != null && date != null) {
    final header = _headerKey(_withoutBold(firstLine.group(1)!));
    for (final dateLabel in [day, moonLongDate(date), moonShortDate(date)]) {
      if (header == _headerKey('$dateLabel $sign') ||
          header == _headerKey('$sign $dateLabel')) {
        text = text
            .substring(firstLine.end)
            .replaceFirst(RegExp(r'^(?:[ \t]*(?:\r\n|\n|\r))+'), '');
        break;
      }
    }
  }
  return _withoutBold(text);
}

String _withoutBold(String text) => text.replaceAllMapped(
  RegExp(r'\*\*([\s\S]+?)\*\*'),
  (match) => match.group(1)!,
);

String _headerKey(String text) => text
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('\u0307', '')
    .replaceAll(RegExp(r'[\s·–—|\-:,.\/]+'), '');

/// A conservative sentence boundary; long or unfinished openings stay plain.
int horoscopeOpeningLength(String text) {
  for (final boundary in RegExp(
    r'''[.!?…]+["'”’»)\]]*(?=\s|$)''',
  ).allMatches(text)) {
    final opening = text.substring(0, boundary.end).trim();
    if (opening.runes.length > 160) return 0;
    if (RegExp(
          r'(?:^|\s)(?:dr|prof|doç|sn|vb|vs|örn|bkz|no)\.$',
          caseSensitive: false,
        ).hasMatch(opening) ||
        RegExp(r'(?:^|\s)[A-Za-zÇĞİÖŞÜçğıöşü]\.$').hasMatch(opening)) {
      continue;
    }
    return boundary.end;
  }
  return 0;
}
