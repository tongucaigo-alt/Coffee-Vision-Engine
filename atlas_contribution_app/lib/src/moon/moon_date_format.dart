const _moonMonths = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

/// Display only: storage and publication-day keys retain their ISO format.
String moonLongDate(DateTime date) =>
    '${date.day} ${_moonMonths[date.month - 1]} ${date.year}';

String moonShortDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}.'
    '${date.month.toString().padLeft(2, '0')}.${date.year}';

DateTime? moonDateFromDay(String day) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) return null;
  final date = DateTime.tryParse(day);
  if (date == null ||
      date.year != int.parse(day.substring(0, 4)) ||
      date.month != int.parse(day.substring(5, 7)) ||
      date.day != int.parse(day.substring(8, 10))) {
    return null;
  }
  return date;
}

String moonLongDay(String day) {
  final date = moonDateFromDay(day);
  return date == null ? day : moonLongDate(date);
}

String moonShortDay(String day) {
  final date = moonDateFromDay(day);
  return date == null ? day : moonShortDate(date);
}
