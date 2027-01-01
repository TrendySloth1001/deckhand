const _names = {
  'every_minute': '* * * * *',
  'hourly': '0 * * * *',
  'daily': '0 0 * * *',
  'weekly': '0 0 * * 0',
  'monthly': '0 0 1 * *',
  'yearly': '0 0 1 1 *',
};
const _days = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// The cron expression behind one of Coolify's short names, or the text itself.
String cronOf(String frequency) {
  final f = frequency.trim();
  return _names[f.replaceFirst('@', '')] ?? f.split(RegExp(r'\s+')).join(' ');
}

/// Says a schedule in words, or returns the expression when it is too unusual to word.
String describeSchedule(String? frequency) {
  if (frequency == null || frequency.trim().isEmpty) return 'Not set';
  final cron = cronOf(frequency);
  final parts = cron.split(' ');
  if (parts.length != 5) return cron;
  final [minute, hour, day, month, weekday] = parts;
  final everyDay = day == '*' && month == '*' && weekday == '*';
  final m = int.tryParse(minute), h = int.tryParse(hour);

  if (everyDay && hour == '*') {
    if (minute == '*') return 'Every minute';
    if (m != null) return m == 0 ? 'Every hour' : 'Every hour, $m min past';
    final step = _step(minute);
    if (step != null) return 'Every $step minutes';
  }
  if (everyDay && m != null) {
    final step = _step(hour);
    if (step != null) return 'Every $step hours${m == 0 ? '' : ', $m min past'}';
  }
  if (m == null || h == null) return cron;
  final time = '${'$h'.padLeft(2, '0')}:${'$m'.padLeft(2, '0')}';
  if (everyDay) return 'Every day at $time';
  final d = int.tryParse(day), w = int.tryParse(weekday);
  if (day == '*' && month == '*' && weekday == '1-5') return 'Monday to Friday at $time';
  if (day == '*' && month == '*' && w != null && w >= 0 && w <= 7) return 'Every ${_days[w]} at $time';
  if (d != null && month == '*' && weekday == '*') return 'Day $d of every month at $time';
  if (d == 1 && month == '1' && weekday == '*') return 'Every 1 January at $time';
  return cron;
}

int? _step(String field) => field.startsWith('*/') ? int.tryParse(field.substring(2)) : null;
