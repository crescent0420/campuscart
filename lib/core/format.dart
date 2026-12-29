import 'words.dart';

/// 12000 becomes "RWF 12,000".
String money(int francs) {
  final digits = francs.toString();
  final text = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) text.write(',');
    text.write(digits[i]);
  }
  return 'RWF $text';
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

/// Rule B17: times are stored in UTC and shown in Kigali time, which is always
/// two hours ahead (Rwanda has no summer time).
DateTime inKigali(DateTime time) => time.toUtc().add(const Duration(hours: 2));

String shortDate(DateTime time) {
  final local = inKigali(time);
  return '${local.day} ${tr(_months[local.month - 1])} ${local.year}';
}

String clock(DateTime time) {
  final local = inKigali(time);
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

/// "5 min ago", "3 h ago", "2 days ago", then the date.
String ago(DateTime time, {DateTime? now}) {
  final passed = (now ?? DateTime.now()).difference(time);
  if (passed.inMinutes < 1) return tr('just now');
  if (passed.inHours < 1) return tr('{0} min ago', [passed.inMinutes]);
  if (passed.inDays < 1) return tr('{0} h ago', [passed.inHours]);
  if (passed.inDays < 7) return count(passed.inDays, '{0} day ago', '{0} days ago');
  return shortDate(time);
}

/// How long is left, rounded up: "5 hours", "12 days".
String timeLeft(DateTime end, {DateTime? now}) {
  final minutes = (end.difference(now ?? DateTime.now()).inSeconds / 60).ceil();
  if (minutes <= 0) return tr('no time');
  if (minutes < 60) return count(minutes, '{0} minute', '{0} minutes');
  if (minutes <= 48 * 60) return count((minutes / 60).ceil(), '{0} hour', '{0} hours');
  return count((minutes / (24 * 60)).ceil(), '{0} day', '{0} days');
}

/// The number in a sentence: `count(2, '{0} day', '{0} days')`.
String count(int number, String one, String many) => tr(number == 1 ? one : many, [number]);
