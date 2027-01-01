import 'package:flutter/widgets.dart';

import '../../../ui/ui.dart';

/// The kinds of database Coolify can run.
enum DbEngine {
  postgresql('PostgreSQL', LucideIcons.database, configField: 'postgres_conf', backups: true, restores: true),
  mysql('MySQL', LucideIcons.database, configField: 'mysql_conf', backups: true, restores: true),
  mariadb('MariaDB', LucideIcons.database, configField: 'mariadb_conf', backups: true, restores: true),
  mongodb('MongoDB', LucideIcons.leaf, configField: 'mongo_conf', backups: true, restores: true),
  redis('Redis', LucideIcons.zap, configField: 'redis_conf'),
  keydb('KeyDB', LucideIcons.zap, configField: 'keydb_conf'),
  dragonfly('Dragonfly', LucideIcons.zap),
  clickhouse('ClickHouse', LucideIcons.chartColumn, backups: true),
  sqlite('SQLite', LucideIcons.fileText, network: false, backups: true, restores: true),
  unknown('Database', LucideIcons.database);

  const DbEngine(
    this.label,
    this.icon, {
    this.configField,
    this.network = true,
    this.backups = false,
    this.restores = false,
  });

  /// Coolify says `standalone-postgresql`.
  factory DbEngine.parse(String? type) =>
      values.asNameMap()[(type ?? '').replaceFirst('standalone-', '')] ?? DbEngine.unknown;

  final String label;
  final IconData icon;

  /// The API's name for the configuration file, if this kind has one.
  final String? configField;

  /// False for SQLite: it is a file, with no address to connect to.
  final bool network;
  final bool backups;
  final bool restores;

  /// Its dump can hold one database or the whole server.
  bool get dumpsAll => this == postgresql || this == mysql || this == mariadb;
}
