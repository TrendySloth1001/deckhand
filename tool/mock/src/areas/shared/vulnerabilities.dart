import '../../core/api.dart';
import '../../core/serialize.dart';
import '../../core/store.dart';
import '../../core/validate.dart';
import '../lookup.dart';

const _severities = ['critical', 'high', 'medium', 'low', 'unknown'];
const _statuses = ['update_now', 'update_available', 'no_fix', 'check_needed', 'ok', 'not_checked'];
const _labels = ['Update now', 'Update available', 'No fix yet', 'Check needed', 'No known problems', 'Not checked'];

List<Row> _findings(Row resource) => resource['_findings']! as List<Row>;

bool _scanned(Ctx c, Row resource) => (c.store.serverOf(resource)['settings']! as Row)['is_image_scan_enabled'] == true;

List<(Row, String)> _images(Row resource) => [
  for (final row
      in resource.containsKey('_applications') ? [...subApps(resource), ...subDatabases(resource)] : [resource])
    (row, '${row['image'] ?? row['docker_registry_image_name'] ?? '${row['uuid']}:latest'}'),
];

Row _security(Ctx c, Row resource) {
  final open = [
    for (final row in _findings(resource))
      if (row['state'] != 'ignored') row,
  ];
  int count(String severity) => open.where((row) => row['severity'] == severity).length;
  final exploited = open.where((row) => row['kev'] == true).length;
  final fixable = open.where((row) => row['state'] == 'fixed').toList();
  final status = !_scanned(c, resource)
      ? 'not_checked'
      : exploited > 0
      ? 'update_now'
      : fixable.isNotEmpty
      ? 'update_available'
      : open.isNotEmpty
      ? 'no_fix'
      : 'ok';
  return {
    'status': status,
    'label': _labels[_statuses.indexOf(status)],
    'action': fixable.isEmpty ? null : 'Update ${fixable.first['package']}',
    'check_reason': null,
    'problem_count': open.length,
    'exploited_count': exploited,
    'any_exploited': exploited > 0,
    'critical_count': count('critical'),
    'high_count': count('high'),
    'medium_count': count('medium'),
    'eol': null,
    'checked_at': status == 'not_checked' ? null : isoStamp(DateTime.now().subtract(const Duration(hours: 7))),
    'actions': [
      for (final row in fixable)
        {
          'type': 'update_package',
          'sentence': 'Update ${row['package']} from ${row['version']} to ${row['fixed_in']}.',
          'target': row['fixed_in'],
          'copy': '${row['package']}@${row['fixed_in']}',
          'image': _images(resource).first.$2,
          'ref': null,
        },
    ],
  };
}

/// A comma-separated filter; unknown values are a 422.
List<String> _filter(Ctx c, String name, List<String> allowed) {
  final values = [
    for (final value in (c.q(name) ?? '').toLowerCase().split(','))
      if (value.trim().isNotEmpty) value.trim(),
  ];
  if (!allowed.toSet().containsAll(values)) {
    throw ApiError.invalid({
      name: ['Allowed values: ${allowed.join(', ')}.'],
    });
  }
  return values;
}

void registerVulnerabilities(Api api) {
  api.get('/vulnerabilities', (c) {
    final wanted = _filter(c, 'status', _statuses);
    final entries = [for (final resource in c.store.resources) (resource, _security(c, resource))]
      ..removeWhere((entry) => wanted.isNotEmpty && !wanted.contains(entry.$2['status']));
    entries.sort((a, b) {
      final byStatus = _statuses.indexOf('${a.$2['status']}').compareTo(_statuses.indexOf('${b.$2['status']}'));
      return byStatus != 0 ? byStatus : '${a.$1['name']}'.compareTo('${b.$1['name']}');
    });
    return {
      'resources': [
        for (final (resource, security) in entries)
          {
            'uuid': resource['uuid'],
            'name': resource['name'],
            'type': typeOf(resource).startsWith('standalone') ? 'database' : typeOf(resource),
            'project_uuid': c.store.projectOf(resource)['uuid'],
            'environment_uuid': c.store.environmentOf(resource)['uuid'],
            'server_uuid': c.store.serverOf(resource)['uuid'],
            'images': {'update': (security['actions']! as List).isEmpty ? 0 : 1, 'total': _images(resource).length},
            'security': security,
          },
      ],
    };
  });
  for (final kind in Kind.values) {
    api.get('/${kind.path}/{uuid}/vulnerabilities', (c) {
      validate(c.request.url.queryParameters, {
        'image': 'nullable|string|max:1000',
        'search': 'nullable|string|max:200',
        'page': 'nullable|integer|min:1',
        'per_page': 'nullable|integer|min:1|max:200',
      });
      final states = _filter(c, 'state', ['fixed', 'no_fix', 'ignored']);
      final severities = _filter(c, 'severity', _severities);
      final resource = findResource(c, kind);
      final scanned = _scanned(c, resource);
      final images = scanned ? _images(resource) : const <(Row, String)>[];
      final search = (c.q('search') ?? '').toLowerCase();
      final found = [
        if (scanned)
          for (final row in _findings(resource))
            if ((states.isEmpty || states.contains(row['state'])) &&
                (severities.isEmpty || severities.contains(row['severity'])) &&
                (c.q('image') == null || c.q('image') == images.first.$2) &&
                '${row['id']} ${row['aliases']} ${row['package']} ${row['version']}'.toLowerCase().contains(search))
              {...row, 'image_ref': images.first.$2, 'owner_uuid': images.first.$1['uuid']},
      ];
      final page = int.parse(c.q('page') ?? '1');
      final size = int.parse(c.q('per_page') ?? '50');
      final security = _security(c, resource);
      return {
        'uuid': resource['uuid'],
        'type': kind.name,
        'off_reason': scanned ? null : 'server',
        'security': scanned ? security : null,
        'images': [
          for (final (index, (owner, image)) in images.indexed)
            {
              'scan_uuid': uid('scan$index${owner['uuid']}'),
              'owner_uuid': owner['uuid'],
              'image_ref': image,
              'scan_status': 'completed',
              'error_code': null,
              'scanned_at': security['checked_at'],
              'truncated': false,
              'security_status': index == 0 ? security['status'] : 'ok',
            },
        ],
        'findings': found.skip((page - 1) * size).take(size).toList(),
        'pagination': {'page': page, 'per_page': size, 'total': found.length},
      };
    });
  }
}
