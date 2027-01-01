import '../../../ui/ui.dart';
import '../data/database.dart';
import '../data/engine.dart';

/// Coolify's API refuses an empty value for most settings, so say so before sending it.
String? _keepFilled(Object? v) => v == null ? "Coolify can't save this empty." : null;

String? _atLeast(Object? v, num least) => v is num && v < least ? 'Use $least or more.' : null;

const hiddenText = "Hidden. Your token can't read secrets.";

List<FieldSpec> generalFields(DbEngine engine) => [
  const FieldSpec('name', 'Name', required: true),
  const FieldSpec('description', 'Description'),
  FieldSpec('image', 'Image', required: true, help: 'A published ${engine.label} image, for example from Docker Hub.'),
];

List<FieldSpec> credentialFields(Database db) {
  FieldSpec user(String key, String label) => FieldSpec(key, label, required: true, copyable: true);
  FieldSpec password(String key, String label) => FieldSpec(
    key,
    label,
    kind: FieldKind.secret,
    // Coolify refuses an empty password.
    required: db.json[key] != null,
    emptyText: db.canRead(key) ? 'Not set' : hiddenText,
    hint: db.canRead(key) ? null : 'Leave empty to keep the current one',
  );
  FieldSpec initial(String key) => FieldSpec(
    key,
    'Initial database',
    required: true,
    copyable: true,
    editable: !db.hasStarted,
    help: db.hasStarted ? 'Now it can only be changed in the database itself.' : 'Made on the first start.',
  );
  return switch (db.engine) {
    DbEngine.postgresql => [
      user('postgres_user', 'Username'),
      password('postgres_password', 'Password'),
      initial('postgres_db'),
    ],
    DbEngine.mysql => [
      password('mysql_root_password', 'Root password'),
      user('mysql_user', 'Normal user'),
      password('mysql_password', 'Normal user password'),
      initial('mysql_database'),
    ],
    DbEngine.mariadb => [
      password('mariadb_root_password', 'Root password'),
      user('mariadb_user', 'Normal user'),
      password('mariadb_password', 'Normal user password'),
      initial('mariadb_database'),
    ],
    DbEngine.mongodb => [
      user('mongo_initdb_root_username', 'Username'),
      password('mongo_initdb_root_password', 'Password'),
      initial('mongo_initdb_database'),
    ],
    DbEngine.redis => [password('redis_password', 'Password')],
    DbEngine.keydb => [password('keydb_password', 'Password')],
    DbEngine.dragonfly => [password('dragonfly_password', 'Password')],
    DbEngine.clickhouse => [
      user('clickhouse_admin_user', 'Username'),
      password('clickhouse_admin_password', 'Password'),
    ],
    DbEngine.sqlite || DbEngine.unknown => const [],
  };
}

const _firstStartOnly = 'Used only on the first start, when PostgreSQL creates its data folder.';

List<FieldSpec> initializationFields(Database db) => [
  for (final (key, label) in const [
    ('postgres_initdb_args', 'Initial database arguments'),
    ('postgres_host_auth_method', 'Host authentication method'),
  ])
    FieldSpec(
      key,
      label,
      help: _firstStartOnly,
      emptyText: 'Image default',
      validate: db.json[key] == null ? null : _keepFilled,
    ),
];

List<FieldSpec> configurationFields(Database db) => [
  FieldSpec(
    db.engine.configField!,
    'Custom configuration',
    kind: FieldKind.code,
    emptyText: db.canRead(db.engine.configField!) ? 'Image default' : hiddenText,
    validate: (v) => v == null ? "Coolify can't save an empty file. Keep at least a comment line." : null,
  ),
];

const sqliteFields = [
  FieldSpec(
    'sqlite_databases',
    'File names',
    required: true,
    hint: 'database.sqlite',
    help:
        'Separate names with commas. Missing files are made on the next start. Removing a name does not delete its file.',
  ),
];

String _limit(Object? v) => v == null || '$v' == '0' ? 'No limit' : '$v';

const limitFields = [
  FieldSpec(
    'limits_cpus',
    'Number of CPUs',
    validate: _keepFilled,
    display: _limit,
    help: 'For example 1.5. 0 means no limit.',
  ),
  FieldSpec(
    'limits_cpuset',
    'CPU sets',
    hint: '0-2',
    emptyText: 'Any',
    help: 'Which CPU cores it may use, for example 0-2 or 0,1.',
  ),
  FieldSpec(
    'limits_cpu_shares',
    'CPU weight',
    kind: FieldKind.number,
    validate: _keepFilled,
    help: 'Its share when CPUs are busy. 1024 is normal.',
  ),
  FieldSpec(
    'limits_memory',
    'Maximum memory',
    validate: _keepFilled,
    display: _limit,
    help: 'For example 512m or 2g. 0 means no limit.',
  ),
  FieldSpec(
    'limits_memory_reservation',
    'Soft memory limit',
    validate: _keepFilled,
    display: _limit,
    help: 'Used when the server runs low on memory. 0 means no limit.',
  ),
  FieldSpec(
    'limits_memory_swap',
    'Maximum swap',
    validate: _keepFilled,
    display: _limit,
    help: 'Memory and swap together. 0 means no limit.',
  ),
  FieldSpec(
    'limits_memory_swappiness',
    'Swappiness',
    kind: FieldKind.number,
    validate: _swappiness,
    help: 'From 0 (avoid swap) to 100.',
  ),
];

String? _swappiness(Object? v) => v is num && v >= 0 && v <= 100 ? null : 'Use a number from 0 to 100.';
String? _fromOne(Object? v) => _keepFilled(v) ?? _atLeast(v, 1);
String? _fromZero(Object? v) => _keepFilled(v) ?? _atLeast(v, 0);
String _seconds(Object? v) => v == null ? 'Not set' : '$v seconds';

const healthFields = [
  FieldSpec(
    'health_check_enabled',
    'Health check',
    kind: FieldKind.toggle,
    help: 'Docker asks the database if it is healthy. Without it, Coolify only knows whether it runs.',
  ),
  FieldSpec(
    'health_check_interval',
    'Interval',
    kind: FieldKind.number,
    validate: _fromOne,
    display: _seconds,
    help: 'Seconds between checks.',
  ),
  FieldSpec(
    'health_check_timeout',
    'Timeout',
    kind: FieldKind.number,
    validate: _fromOne,
    display: _seconds,
    help: 'Seconds to wait for an answer.',
  ),
  FieldSpec(
    'health_check_retries',
    'Retries',
    kind: FieldKind.number,
    validate: _fromOne,
    help: 'Failed checks before it counts as unhealthy.',
  ),
  FieldSpec(
    'health_check_start_period',
    'Start period',
    kind: FieldKind.number,
    validate: _fromZero,
    display: _seconds,
    help: 'Seconds it may take to start before failures count.',
  ),
];

const advancedFields = [
  FieldSpec(
    'is_log_drain_enabled',
    'Forward logs to the server drain',
    kind: FieldKind.toggle,
    help: 'The log drain must be on for the server.',
  ),
  FieldSpec(
    'include_coolify_default_variables',
    'Add Coolify variables',
    kind: FieldKind.toggle,
    help: 'Adds the COOLIFY_* variables to the environment.',
  ),
  FieldSpec(
    'redact_all_env_values_in_logs',
    'Hide all variable values in logs',
    kind: FieldKind.toggle,
    help: 'When off, only locked values, passwords and secrets are hidden.',
  ),
];

String? portProblem(Object? v) =>
    v is num && v >= 1024 && v <= 65535 && v == v.toInt() ? null : 'Use a port from 1024 to 65535.';

const publicFields = [
  FieldSpec(
    'public_port',
    'Public port',
    kind: FieldKind.number,
    required: true,
    validate: portProblem,
    help: 'From 1024 to 65535, and not used by another database.',
  ),
  FieldSpec(
    'public_port_timeout',
    'Proxy timeout',
    kind: FieldKind.number,
    validate: _fromOne,
    display: _seconds,
    help: 'Seconds before a quiet connection is closed. 3600 is normal.',
  ),
];
