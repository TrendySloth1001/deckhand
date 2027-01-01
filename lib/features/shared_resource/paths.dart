import 'resource_ref.dart';

// Pages that only this section links to.
String storagePath(ResourceRef r, String storage) => '/${r.kind.path}/${r.uuid}/storages/$storage';
String taskPath(ResourceRef r, String task) => '/${r.kind.path}/${r.uuid}/tasks/$task';
String secretManagerPath(ResourceRef r) => '/more/secret-managers/${r.kind.path}/${r.uuid}';
String integrationTokenPath(String uuid) => '/more/integration-tokens/$uuid';
String serviceDnsPath(String uuid) => '/more/dns/services/$uuid';
