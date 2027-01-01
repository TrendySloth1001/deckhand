import '../core/store.dart';
import 'domains.dart';
import 'factories.dart';

const _analyticsCompose = '''
services:
  web:
    image: 'registry.example.com/reports/web:3.2'
    environment:
      - DATABASE_URL
    healthcheck:
      test: ["CMD", "wget", "-q", "--spider", "http://localhost:3000/health"]
  worker:
    image: 'registry.example.com/reports/worker:3.2'
  mail-view:
    image: 'registry.example.com/reports/mail-view:3.2'
  cache:
    image: 'redis:7-alpine'
''';

void seedResources(Store s, Map<String, Row> at) {
  final main = s.destinations[0];
  final edge = s.destinations[1];
  const github = {'source_type': r'App\Models\GithubApp', 'source_id': 2};
  const checked = {'health_check_enabled': true, 'health_check_path': '/health'};

  final storefront = newApplication(
    s,
    uuid: uid('appstorefront'),
    name: 'storefront',
    environment: at['shop']!,
    destination: main,
    status: 'running:healthy',
    values: {
      ...github,
      ...checked,
      'description': 'The public shop',
      'fqdn': 'https://shop.example.com,https://www.shop.example.com',
      'git_repository': 'acme-example/storefront',
      'git_commit_sha': '3f9c2ab7d1e04856b9a7c0d2e4f6183b5a7c9e01',
      'install_command': 'npm ci',
      'build_command': 'npm run build',
      'start_command': 'npm run start',
      'redirect': 'non-www',
      'limits_memory': '1g',
      'limits_cpus': '1.5',
      'post_deployment_command': 'node scripts/warm-cache.js',
      'watch_paths': 'src/**\npackage.json',
      'custom_labels': storedLabels(
        'traefik.enable=true\ntraefik.http.routers.http-0-storefront.rule=Host(`shop.example.com`)',
      ),
    },
    settings: {'is_preview_deployments_enabled': true},
  );
  final checkout = newApplication(
    s,
    uuid: uid('appcheckout'),
    name: 'checkout-api',
    environment: at['shop']!,
    destination: main,
    buildPack: 'dockerfile',
    status: 'running:unhealthy',
    values: {
      ...github,
      ...checked,
      'description': 'Takes orders and payments',
      'fqdn': 'https://checkout.example.com',
      'git_repository': 'acme-example/checkout-api',
      'git_commit_sha': 'b81d5e0c4a7f2963d0e8b1c5a9f74326e0d1c2b3',
      'ports_exposes': '8080',
      'base_directory': '/services/checkout',
      'restart_count': 4,
      'last_restart_at': stamp(DateTime.now().subtract(const Duration(minutes: 12))),
      'last_restart_type': 'crash',
    },
  );
  final resizer = newApplication(
    s,
    uuid: uid('appresizer'),
    name: 'image-resizer',
    environment: at['shop']!,
    destination: main,
    buildPack: 'dockerimage',
    status: 'running:unknown',
    values: {
      'fqdn': 'http://images.example.com',
      'docker_registry_image_name': 'registry.example.com/tools/image-resizer',
      'docker_registry_image_tag': '1.8.2',
      'git_repository': 'coollabsio/coolify',
      'ports_exposes': '9000',
      'ports_mappings': '9000:9000',
    },
  );
  final staging = newApplication(
    s,
    uuid: uid('appstorefrontstaging'),
    name: 'storefront-staging',
    environment: at['shop-staging']!,
    destination: main,
    status: 'running:healthy',
    values: {
      ...github,
      ...checked,
      'fqdn': 'https://staging.shop.example.com',
      'git_repository': 'acme-example/storefront',
      'git_branch': 'develop',
      'git_commit_sha': '77aa10c2d3e4f5061728394a5b6c7d8e9f001122',
      'is_http_basic_auth_enabled': true,
      'http_basic_auth_username': 'preview',
      'http_basic_auth_password': 'FAKE-basic-auth',
    },
  );
  final reports = newApplication(
    s,
    uuid: uid('appreports'),
    name: 'reports',
    environment: at['reports']!,
    destination: main,
    buildPack: 'dockercompose',
    status: 'running:healthy',
    values: {
      'git_repository': 'https://git.example.com/acme-example/reports.git',
      'git_commit_sha': 'c0ffee1234567890c0ffee1234567890c0ffee12',
      'docker_compose_raw': _analyticsCompose,
      'docker_compose': _analyticsCompose,
      // Older versions of Coolify saved mail-view as mail_view.
      'docker_compose_domains':
          '{"web":{"domain":"https://reports.example.com"},"mail_view":{"domain":"https://mail.reports.example.com"}}',
      'domain_port_overrides': {'https://mail.reports.example.com': 8025},
    },
  );
  final guides = newApplication(
    s,
    uuid: uid('appguides'),
    name: 'guides',
    environment: at['tools']!,
    destination: edge,
    buildPack: 'static',
    values: {
      'description': 'Lives on the server that is offline',
      'fqdn': 'https://guides.internal.example.com',
      'git_repository': 'https://git.example.com/acme-example/guides.git',
      'git_commit_sha': '0123456789abcdef0123456789abcdef01234567',
      'ports_exposes': '80',
      'publish_directory': '/dist',
    },
    settings: {'is_static': true},
  );
  final importer = newApplication(
    s,
    uuid: uid('appimporter'),
    name: 'stock-importer',
    environment: at['tools-dev']!,
    destination: main,
    buildPack: 'dockerfile',
    status: 'restarting:unhealthy',
    values: {
      'git_repository': 'acme-example/stock-importer',
      'git_commit_sha': '9e8d7c6b5a49382716f5e4d3c2b1a0998877665f',
      'restart_count': 7,
      'last_restart_type': 'crash',
      'dockerfile':
          'FROM python:3.13-slim\nWORKDIR /app\nCOPY . .\nRUN pip install -r requirements.txt\nCMD ["python", "import.py"]\n',
    },
  );
  final newsletter = newApplication(
    s,
    uuid: uid('appnewsletter'),
    name: 'newsletter',
    environment: at['long']!,
    destination: main,
    values: {
      ...github,
      'description': 'Every deployment of this application fails to build',
      'fqdn': 'https://news.example.com',
      'git_repository': 'acme-example/newsletter',
      'git_commit_sha': 'deadbeef00112233445566778899aabbccddeeff',
      '_failsToBuild': true,
    },
  );
  final long = newApplication(
    s,
    uuid: uid('applong'),
    name: 'transactional-messages-gateway-with-retries-and-delivery-reports-for-all-regions-v2',
    environment: at['long']!,
    destination: main,
    status: 'running:healthy',
    values: {
      ...github,
      ...checked,
      'fqdn': 'https://transactional-messages-gateway-for-all-regions.communication.internal.example.com',
      'git_repository': 'acme-example/transactional-messages-gateway-with-retries-and-delivery-reports',
      'git_branch': 'feature/delivery-reports-for-every-region-and-channel',
      'git_commit_sha': '5566778899aabbccddeeff00112233445566778a',
    },
  );
  s.applications.addAll([storefront, checkout, resizer, staging, reports, guides, importer, newsletter, long]);

  _databases(s, at, main);
  _services(s, at, main);
  _details(s);
}

void _databases(Store s, Map<String, Row> at, Row main) {
  s.databases.addAll([
    newDatabase(
      s,
      uuid: uid('dbshoppostgres'),
      engine: 'postgresql',
      name: 'shop-postgres',
      environment: at['shop']!,
      destination: main,
      status: 'running:healthy',
      values: {
        'description': 'Orders and customers',
        'postgres_user': 'shop',
        'postgres_password': 'FAKE-postgres-password',
        'postgres_db': 'shop',
        'postgres_conf': 'max_connections = 200\nshared_buffers = 512MB\n',
        'is_public': true,
        'public_port': 54320,
        'limits_memory': '2g',
      },
    ),
    newDatabase(
      s,
      uuid: uid('dbshopredis'),
      engine: 'redis',
      name: 'shop-cache',
      environment: at['shop']!,
      destination: main,
      status: 'running:healthy',
      values: {'redis_password': 'FAKE-redis-password'},
    ),
    newDatabase(
      s,
      uuid: uid('dbstagingmysql'),
      engine: 'mysql',
      name: 'staging-mysql',
      environment: at['shop-staging']!,
      destination: main,
      values: {'description': 'Stopped when nobody tests'},
    ),
    newDatabase(
      s,
      uuid: uid('dbtoolsmongo'),
      engine: 'mongodb',
      name: 'tools-mongo',
      environment: at['tools']!,
      destination: main,
      status: 'running:healthy',
    ),
    newDatabase(
      s,
      uuid: uid('dbreportsclickhouse'),
      engine: 'clickhouse',
      name: 'reports-clickhouse',
      environment: at['reports']!,
      destination: main,
      status: 'running:unhealthy',
    ),
  ]);
}

void _services(Store s, Map<String, Row> at, Row main) {
  final wiki = newService(
    s,
    uuid: uid('servicewiki'),
    name: 'team-wiki',
    description: 'Notes and handbooks',
    environment: at['tools']!,
    destination: main,
    compose:
        "services:\n  wiki:\n    image: 'registry.example.com/wiki/server:2.5'\n"
        "    volumes:\n      - 'wiki-uploads:/app/uploads'\n"
        "  search:\n    image: 'registry.example.com/wiki/search:1.9'\n"
        "  postgresql:\n    image: 'postgres:16-alpine'\n"
        "  redis:\n    image: 'redis:7-alpine'\n",
  );
  wiki['_applications'] = [
    newServiceApplication(
      s,
      wiki,
      uuid: uid('subwikiweb'),
      name: 'wiki',
      humanName: 'Wiki',
      image: 'registry.example.com/wiki/server:2.5',
      fqdn: 'https://wiki.example.com',
      status: 'running:healthy',
    ),
    newServiceApplication(
      s,
      wiki,
      uuid: uid('subwikisearch'),
      name: 'search',
      image: 'registry.example.com/wiki/search:1.9',
      status: 'running:healthy',
    ),
  ];
  wiki['_databases'] = [
    newServiceDatabase(
      s,
      wiki,
      uuid: uid('subwikipostgres'),
      name: 'postgresql',
      image: 'postgres:16-alpine',
      status: 'running:healthy',
    ),
    newServiceDatabase(
      s,
      wiki,
      uuid: uid('subwikiredis'),
      name: 'redis',
      image: 'redis:7-alpine',
      status: 'running:healthy',
    ),
  ];

  final queue = newService(
    s,
    uuid: uid('servicequeue'),
    name: 'job-queue',
    description: 'One of its containers is down',
    environment: at['shop']!,
    destination: main,
    compose:
        "services:\n  dashboard:\n    image: 'registry.example.com/queue/dashboard:1.4'\n"
        "  worker:\n    image: 'registry.example.com/queue/worker:1.4'\n"
        "  mariadb:\n    image: 'mariadb:11'\n",
  );
  queue['_applications'] = [
    newServiceApplication(
      s,
      queue,
      uuid: uid('subqueuedashboard'),
      name: 'dashboard',
      humanName: 'Dashboard',
      image: 'registry.example.com/queue/dashboard:1.4',
      fqdn: 'https://queue.example.com',
      status: 'running:healthy',
    ),
    newServiceApplication(
      s,
      queue,
      uuid: uid('subqueueworker'),
      name: 'worker',
      image: 'registry.example.com/queue/worker:1.4',
    ),
  ];
  queue['_databases'] = [
    newServiceDatabase(
      s,
      queue,
      uuid: uid('subqueuemariadb'),
      name: 'mariadb',
      image: 'mariadb:11',
      status: 'running:healthy',
    ),
  ];

  final registry = newService(
    s,
    uuid: uid('serviceregistry'),
    name: 'docker-registry-example',
    type: 'docker-registry',
    environment: at['tools-dev']!,
    destination: main,
    compose:
        "services:\n  registry:\n    image: 'registry:3'\n  ui:\n    image: 'registry.example.com/registry/ui:2'\n"
        "  redis:\n    image: 'redis:7-alpine'\n",
  );
  registry['_applications'] = [
    newServiceApplication(
      s,
      registry,
      uuid: uid('subregistry'),
      name: 'registry',
      image: 'registry:3',
      fqdn: 'https://registry.example.com',
    ),
    newServiceApplication(
      s,
      registry,
      uuid: uid('subregistryui'),
      name: 'ui',
      image: 'registry.example.com/registry/ui:2',
    ),
  ];
  registry['_databases'] = [
    newServiceDatabase(s, registry, uuid: uid('subregistryredis'), name: 'redis', image: 'redis:7-alpine'),
  ];
  s.services.addAll([wiki, queue, registry]);
}

/// Variables, storage, tasks, backups, tags, previews and DNS records.
void _details(Store s) {
  Row of(String name) => s.resources.firstWhere((row) => row['uuid'] == uid(name));
  List<Row> list(Row row, String key) => row[key]! as List<Row>;
  final now = DateTime.now();

  final storefront = of('appstorefront');
  list(storefront, '_envs').addAll([
    newEnv(s, storefront, uuid: uid('envvarnode'), key: 'NODE_ENV', value: 'production'),
    newEnv(
      s,
      storefront,
      uuid: uid('envvardatabase'),
      key: 'DATABASE_URL',
      value: 'postgres://shop:FAKE@${uid('dbshoppostgres')}:5432/shop',
      comment: 'Internal address of shop-postgres',
    ),
    newEnv(
      s,
      storefront,
      uuid: uid('envvaronce'),
      key: 'PAYMENT_SECRET',
      value: 'FAKE-payment-secret',
      shownOnce: true,
      buildtime: false,
    ),
    newEnv(
      s,
      storefront,
      uuid: uid('envvarmultiline'),
      key: 'FEATURE_FLAGS',
      value: '{\n  "new_cart": true,\n  "gift_cards": false,\n  "languages": ["en", "xx"]\n}',
      multiline: true,
      literal: true,
    ),
    newEnv(s, storefront, uuid: uid('envvarshared'), key: 'SUPPORT_EMAIL', value: '{{team.SUPPORT_EMAIL}}'),
    newEnv(s, storefront, uuid: uid('envvarempty'), key: 'ANALYTICS_ID'),
  ]);
  list(storefront, '_previewEnvs').addAll([
    newEnv(s, storefront, uuid: uid('envvarpreviewnode'), key: 'NODE_ENV', value: 'preview', preview: true),
    newEnv(
      s,
      storefront,
      uuid: uid('envvarpreviewdb'),
      key: 'DATABASE_URL',
      value: 'postgres://preview:FAKE@preview.example.com:5432/shop',
      preview: true,
    ),
  ]);
  final uploads = newVolume(
    s,
    storefront,
    uuid: uid('volumestorefront'),
    name: '${storefront['uuid']}-uploads',
    path: '/app/uploads',
  );
  uploads['_backup'] = {
    ...s.base(uid('volumebackup')),
    'frequency': '0 3 * * *',
    'enabled': true,
    'save_s3': true,
    'disable_local_backup': false,
    'stop_during_backup': false,
    's3_storage_uuids': [uid('storagebackups')],
    'retention_amount_locally': 7,
    'retention_days_locally': 0,
    'retention_max_storage_locally': 0,
    'retention_amount_s3': 14,
    'retention_days_s3': 0,
    'retention_max_storage_s3': 0,
    'timeout': 3600,
    'missing_backup_notification_days': 2,
    '_executions': <Row>[
      for (var day = 0; day < 6; day++)
        volumeExecution(
          s,
          at: now.subtract(Duration(days: day, hours: 4)),
          status: day == 2 ? 'failed' : 'success',
          size: day == 2 ? null : 48200311 - day * 91000,
          message: day == 2 ? 'tar: write error: No space left on device' : null,
        ),
    ],
  };
  list(storefront, '_storages').addAll([
    uploads,
    newFileStorage(
      s,
      storefront,
      uuid: uid('filestorefront'),
      fsPath: '/data/coolify/applications/${storefront['uuid']}/robots.txt',
      path: '/app/public/robots.txt',
      content: 'User-agent: *\nDisallow: /cart\n',
    ),
    newFileStorage(
      s,
      storefront,
      uuid: uid('dirstorefront'),
      fsPath: '/data/coolify/applications/${storefront['uuid']}/media',
      path: '/app/media',
      directory: true,
    ),
  ]);
  final cache = newTask(
    s,
    uuid: uid('taskcache'),
    name: 'Clear expired carts',
    command: 'node scripts/clear-carts.js --older-than 30d',
    frequency: '0 * * * *',
  );
  cache['_executions'] = <Row>[
    for (var hour = 0; hour < 12; hour++)
      newTaskExecution(
        s,
        at: now.subtract(Duration(hours: hour, minutes: now.minute)),
        status: hour == 3 ? 'failed' : 'success',
        message: hour == 3 ? 'Error: connect ECONNREFUSED 192.0.2.10:5432' : 'Removed ${hour * 7 + 2} carts',
        duration: 1.4 + hour * 0.1,
        retries: hour == 3 ? 2 : 0,
      ),
  ];
  final sitemap = newTask(
    s,
    uuid: uid('tasksitemap'),
    name: 'Rebuild sitemap',
    command: 'npm run sitemap',
    frequency: 'daily',
    enabled: false,
  );
  list(storefront, '_tasks').addAll([cache, sitemap]);
  list(storefront, '_previews').addAll([
    newPreview(
      s,
      uuid: uid('preview41'),
      pullRequestId: 41,
      url: 'https://git.example.com/acme-example/storefront/pull/41',
      gitType: 'github',
      status: 'running:healthy',
      fqdn: 'https://41.shop.example.com',
    )..['domain_port_overrides'] = {'https://41.shop.example.com': 3001},
    newPreview(
      s,
      uuid: uid('preview44'),
      pullRequestId: 44,
      url: 'https://git.example.com/acme-example/storefront/pull/44',
      gitType: 'github',
      fqdn: 'https://44.shop.example.com',
    ),
  ]);
  list(storefront, '_dns').add({
    'uuid': uid('dnsshop'),
    'hostname': 'shop.example.com',
    'type': 'A',
    'address': '192.0.2.10',
    'owned': true,
    'integration_token_uuid': uid('integrationdns'),
  });
  storefront['_secretManager'] = {
    'integration_token_uuid': uid('integrationsecrets'),
    'provider': 'doppler',
    'settings': {'project': 'storefront', 'config': 'production'},
  };
  list(storefront, '_tags').addAll([s.tags[0], s.tags[1]]);

  final checkout = of('appcheckout');
  list(checkout, '_envs').addAll([
    newEnv(s, checkout, key: 'PORT', value: '8080'),
    newEnv(s, checkout, key: 'QUEUE_URL', value: 'https://queue.example.com'),
  ]);
  list(checkout, '_tags').add(s.tags[0]);
  final reports = of('appreports');
  list(reports, '_previews').add(
    newPreview(
      s,
      uuid: uid('preview7'),
      pullRequestId: 7,
      gitType: 'gitea',
      fqdn: 'https://7.reports.example.com',
    )..addAll({
      'docker_compose_domains':
          '{"web":{"domain":"https://7.reports.example.com"},"worker":{"domain":""},"mail-view":{"domain":"https://mail.7.reports.example.com"}}',
      'domain_port_overrides': {'https://7.reports.example.com': 3000, 'https://mail.7.reports.example.com': 8025},
    }),
  );
  list(reports, '_envs').add(newEnv(s, reports, key: 'DATABASE_URL', value: 'clickhouse://FAKE'));
  list(of('appimporter'), '_tags').add(s.tags[2]);

  final postgres = of('dbshoppostgres');
  list(postgres, '_envs').add(newEnv(s, postgres, uuid: uid('envvarpostgres'), key: 'TZ', value: 'UTC'));
  for (final database in s.databases) {
    final engine = '${database['database_type']}'.replaceFirst('standalone-', '');
    list(database, '_storages').add(
      newVolume(
        s,
        database,
        uuid: uid('volume${database['name']}'.replaceAll('-', '')),
        name: '$engine-data-${database['uuid']}',
        path: switch (engine) {
          'postgresql' => '/var/lib/postgresql/data',
          'mysql' => '/var/lib/mysql',
          'mongodb' => '/data/db',
          'clickhouse' => '/bitnami/clickhouse',
          _ => '/data',
        },
      ),
    );
  }
  list(postgres, '_tags').add(s.tags[0]);
  final nightly = newBackup(
    s,
    postgres,
    uuid: uid('backupnightly'),
    frequency: '0 2 * * *',
    values: {
      'databases_to_backup': 'shop',
      'save_s3': true,
      's3_storage_id': s.s3Storages.first['id'],
      's3_storage_uuid': s.s3Storages.first['uuid'],
      's3_storage_uuids': [s.s3Storages.first['uuid']],
      'missing_backup_notification_days': 2,
    },
  );
  nightly['_executions'] = <Row>[
    for (var day = 0; day < 10; day++)
      newBackupExecution(
        s,
        nightly,
        postgres,
        uuid: uid('backuprun$day'),
        at: now.subtract(Duration(days: day, hours: 6)),
        status: day == 1 || day == 6 ? 'failed' : 'success',
        message: day == 1 || day == 6
            ? 'pg_dump: error: connection to server on socket "/var/run/postgresql/.s.PGSQL.5432" failed: FATAL: the database system is shutting down'
            : null,
        size: day == 1 || day == 6 ? null : 184320512 - day * 1200331,
      ),
  ];
  final weekly = newBackup(
    s,
    postgres,
    uuid: uid('backupweekly'),
    frequency: 'weekly',
    values: {'enabled': false, 'dump_all': true},
  );
  list(postgres, '_backups').addAll([nightly, weekly]);
  final mongo = of('dbtoolsmongo');
  final mongoBackup = newBackup(s, mongo, uuid: uid('backupmongo'), frequency: 'daily');
  list(mongoBackup, '_executions').add(
    newBackupExecution(
      s,
      mongoBackup,
      mongo,
      at: now.subtract(const Duration(hours: 9)),
      status: 'success',
      size: 7340032,
    ),
  );
  list(mongo, '_backups').add(mongoBackup);

  final wiki = of('servicewiki');
  final web = list(wiki, '_applications').first;
  list(wiki, '_envs').addAll([
    newEnv(s, wiki, uuid: uid('envvarwiki'), key: 'SERVICE_FQDN_WIKI', value: 'https://wiki.example.com'),
    newEnv(s, wiki, key: 'SERVICE_PASSWORD_POSTGRES', value: 'FAKE-wiki-password'),
  ]);
  list(wiki, '_storages').addAll([
    newVolume(
      s,
      web,
      uuid: uid('volumewiki'),
      name: '${wiki['uuid']}_wiki-uploads',
      path: '/app/uploads',
      type: r'App\Models\ServiceApplication',
    ),
    newVolume(
      s,
      list(wiki, '_databases').first,
      uuid: uid('volumewikipostgres'),
      name: '${wiki['uuid']}_postgres-data',
      path: '/var/lib/postgresql/data',
      type: r'App\Models\ServiceDatabase',
    ),
  ]);
  final reindex = newTask(
    s,
    uuid: uid('taskreindex'),
    name: 'Rebuild search index',
    command: 'bin/reindex --all',
    frequency: '30 4 * * 1',
    container: 'search',
  );
  list(reindex, '_executions').add(
    newTaskExecution(
      s,
      at: now.subtract(const Duration(days: 3)),
      status: 'success',
      message: 'Indexed 1284 pages',
      duration: 38.2,
    ),
  );
  list(wiki, '_tasks').add(reindex);
  list(wiki, '_tags').add(s.tags[1]);
  list(wiki, '_dns').add({
    'uuid': uid('dnswiki'),
    'hostname': 'wiki.example.com',
    'type': 'A',
    'address': '192.0.2.10',
    'owned': true,
    'integration_token_uuid': uid('integrationdns'),
  });
}

Row volumeExecution(
  Store s, {
  String? uuid,
  required DateTime at,
  required String status,
  int? size,
  String? message,
}) => {
  'uuid': uuid ?? s.newUuid(),
  'status': status,
  'size': size,
  'filename': size == null ? null : '/data/coolify/backups/volumes/volume-${at.millisecondsSinceEpoch ~/ 1000}.tar.gz',
  's3_uploaded': size == null ? null : true,
  'local_storage_deleted': false,
  's3_storage_deleted': false,
  'created_at': isoStamp(at),
  'finished_at': status == 'running' ? null : isoStamp(at.add(const Duration(seconds: 20))),
  'message': message,
};
