import '../../core/api.dart';
import '../../core/serialize.dart';
import '../../core/store.dart';
import '../../core/validate.dart';
import '../../data/factories.dart';
import '../lookup.dart';

String _normal(Object? name) => '$name'.replaceAll(RegExp('<[^>]*>'), '').trim().toLowerCase();

/// The tags of the team, and the tags on a resource.
void registerTags(Api api) {
  api.get(
    '/tags',
    (c) => [
      for (final tag in [...c.store.tags]..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'))) tagJson(tag),
    ],
  );
  String nameOf(Ctx c) {
    c.requireJson();
    validate(c.body, {'name': 'required|string|min:2|max:255'}, allowed: ['name'], plainMessages: true);
    return _normal(c.body['name']);
  }

  void checkFree(Ctx c, String name, {Row? except}) {
    if (c.store.tags.any((row) => row != except && row['name'] == name)) {
      c.fail(409, 'Tag with this name already exists.');
    }
  }

  Row find(Ctx c, String param) => c.store.find(c.store.tags, c.p(param)) ?? c.fail(404, 'Tag not found.');

  api.post('/tags', (c) {
    final name = nameOf(c);
    checkFree(c, name);
    final tag = newTag(c.store, name);
    c.store.tags.add(tag);
    c.audit('api.tag.created', type: 'tag', resource: tag);
    return c.json(tagJson(tag), 201);
  });
  api.patch('/tags/{uuid}', (c) {
    final name = nameOf(c);
    final tag = find(c, 'uuid');
    checkFree(c, name, except: tag);
    tag['name'] = name;
    c.store.touch(tag);
    c.audit('api.tag.updated', type: 'tag', resource: tag);
    return tagJson(tag);
  });
  api.delete('/tags/{uuid}', (c) {
    final tag = find(c, 'uuid');
    c.store.tags.remove(tag);
    for (final resource in c.store.resources) {
      (resource['_tags']! as List<Row>).remove(tag);
    }
    c.audit('api.tag.deleted', type: 'tag', resource: tag);
    return {'message': 'Tag deleted.'};
  });

  for (final kind in Kind.values) {
    final path = '/${kind.path}/{uuid}/tags';
    List<Row> tagsOf(Row resource) => resource['_tags']! as List<Row>;
    api.get(path, (c) => [...tagsOf(findResource(c, kind)).map(tagJson)]);
    api.post(path, (c) {
      c.requireJson();
      final resource = findResource(c, kind);
      if (c.has('tag_name') && c.has('tag_names')) {
        throw ApiError.invalid({
          'tag_name': ['Provide either tag_name or tag_names, not both.'],
        });
      }
      validate(
        c.body,
        {'tag_name': 'required_without:tag_names|string', 'tag_names': 'required_without:tag_name|array|min:1'},
        allowed: ['tag_name', 'tag_names'],
        plainMessages: true,
      );
      final names = (c.body['tag_names'] as List<Object?>? ?? [c.body['tag_name']]).map(_normal).toSet();
      if (names.any((name) => name.length < 2)) {
        throw ApiError.invalid({
          'tag_name': ['Each tag name must be at least 2 characters after sanitization.'],
        });
      }
      attachTags(c, resource, names);
      return c.json([...tagsOf(resource).map(tagJson)], 201);
    });
    api.delete('$path/{tag_uuid}', (c) {
      final resource = findResource(c, kind);
      final tag = find(c, 'tag_uuid');
      if (!tagsOf(resource).remove(tag)) {
        c.fail(404, 'Tag not found on resource.');
      }
      return {'message': 'Tag removed.'};
    });
  }
}

/// Puts tags on a resource and makes the ones that are new.
void attachTags(Ctx c, Row resource, Iterable<Object?> names) {
  final tags = resource['_tags']! as List<Row>;
  for (final name in names.map(_normal)) {
    var tag = c.store.tags.where((row) => row['name'] == name).firstOrNull;
    if (tag == null) c.store.tags.add(tag = newTag(c.store, name));
    if (!tags.contains(tag)) tags.add(tag);
  }
}
