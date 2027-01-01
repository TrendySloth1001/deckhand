import 'package:flutter/material.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../widgets/settings_card.dart';

String _orNone(Object? v) => v == null || '$v' == '0' ? 'No limit' : '$v';

String? _size(Object? v) => v == null || RegExp(r'^\d+(\.\d+)?[bkmgBKMG]?$').hasMatch('$v')
    ? null
    : 'Use a number with b, k, m or g, such as 512m.';

List<Widget> limitSettings(AppInfo app) => [
  SettingsCard(
    app,
    title: 'CPU',
    fields: const [
      FieldSpec(
        'limits_cpus',
        'CPU limit',
        hint: '1.5',
        help: '0 uses all CPUs. 0.5 is half of one.',
        display: _orNone,
      ),
      FieldSpec(
        'limits_cpuset',
        'CPU set',
        hint: '0-2',
        help: 'Only these cores, such as 0-2 or 0,1,3.',
        emptyText: 'All cores',
      ),
      FieldSpec(
        'limits_cpu_shares',
        'CPU weight',
        kind: FieldKind.number,
        hint: '1024',
        help: 'Its share when the CPU is busy. Docker uses 1024.',
      ),
    ],
  ),
  SettingsCard(
    app,
    title: 'Memory',
    fields: [
      const FieldSpec(
        'limits_memory_reservation',
        'Memory reservation',
        hint: '256m',
        help: 'A soft limit, used when the server is short of memory.',
        display: _orNone,
        validate: _size,
      ),
      const FieldSpec(
        'limits_memory',
        'Memory limit',
        hint: '1g',
        help: 'The most it can use. 0 means no limit.',
        display: _orNone,
        validate: _size,
      ),
      const FieldSpec(
        'limits_memory_swap',
        'Memory and swap limit',
        hint: '2g',
        help: 'Memory and swap together.',
        display: _orNone,
        validate: _size,
      ),
      FieldSpec(
        'limits_memory_swappiness',
        'Swappiness',
        kind: FieldKind.number,
        help: 'How readily memory is swapped out, from 0 to 100.',
        validate: between(0, 100),
      ),
    ],
  ),
];
