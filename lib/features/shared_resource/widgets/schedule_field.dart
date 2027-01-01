import '../../../ui/ui.dart';

const scheduleField = FieldSpec(
  'frequency',
  'Schedule',
  required: true,
  hint: '0 0 * * * or daily',
  help:
      'Use every_minute, hourly, daily, weekly, monthly, yearly, or a cron expression. '
      "Times are in the server's timezone.",
);
