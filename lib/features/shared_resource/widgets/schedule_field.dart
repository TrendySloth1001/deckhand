import '../../../ui/ui.dart';
import '../data/schedule_time.dart';

const _own = 'own';
const _usual = [
  Option('hourly', 'Every hour'),
  Option('daily', 'Every day at 00:00'),
  Option('0 2 * * *', 'Every day at 02:00'),
  Option('weekly', 'Every Sunday at 00:00'),
  Option('monthly', 'Day 1 of every month at 00:00'),
  Option('every_minute', 'Every minute'),
];

String _every(String key) => '$key.every';

/// A choice of usual times, and a box for a cron expression when none of them fits.
///
/// [key] is the API's name for the schedule and [current] the one that is saved. Put [timeValues] in
/// the form's values, and pass what the form gives through [withSchedule] before sending it.
List<FieldSpec> timeFields(
  String timezone, {
  String? current,
  String key = 'frequency',
  String label = 'How often',
  String? help,
}) => [
  FieldSpec(
    _every(key),
    label,
    kind: FieldKind.select,
    required: true,
    help: [?help, 'Times are in $timezone.'].join(' '),
    options: const [..._usual, Option(_own, 'Another time')],
    display: (_) => describeSchedule(current),
  ),
  FieldSpec(
    key,
    'Cron expression',
    required: true,
    hint: '30 3 * * 1',
    help: 'Minute, hour, day of month, month, day of week. 30 3 * * 1 is Monday at 03:30.',
    visibleWhen: (v) => v[_every(key)] == _own,
  ),
];

/// What the time fields start with. Without a saved schedule that is every day.
Map<String, Object?> timeValues(String? frequency, {String key = 'frequency'}) {
  final match = frequency == null
      ? 'daily'
      : _usual.where((u) => cronOf(u.value) == cronOf(frequency)).firstOrNull?.value;
  return {_every(key): match ?? _own, key: frequency};
}

/// Turns the two time fields into the one the API takes, and drops it when it didn't change.
Map<String, Object?> withSchedule(Map<String, Object?> values, {String? current, String key = 'frequency'}) {
  final out = {...values}..remove(_every(key));
  final every = values[_every(key)] ?? timeValues(current, key: key)[_every(key)];
  final chosen = every == _own ? values[key] ?? current : every;
  out.remove(key);
  // 'daily' and '0 0 * * *' are the same time.
  final same = chosen == current || (chosen != null && current != null && cronOf('$chosen') == cronOf(current));
  if (!same) out[key] = chosen;
  return out;
}
