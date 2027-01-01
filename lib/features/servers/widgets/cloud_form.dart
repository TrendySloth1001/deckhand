import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/auth/app_lock.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/cloud.dart';
import '../data/items.dart';
import '../data/servers_repository.dart';
import 'cloud_options.dart';
import 'common.dart';

/// What to create, what it costs, and the button that creates it.
class CloudForm extends ConsumerStatefulWidget {
  const CloudForm({super.key, required this.provider, required this.tokenUuid, required this.catalog});
  final CloudProvider provider;
  final String tokenUuid;
  final CloudCatalog catalog;
  @override
  ConsumerState<CloudForm> createState() => _CloudFormState();
}

class _CloudFormState extends ConsumerState<CloudForm> {
  final _name = TextEditingController();
  final _options = CloudOptions();
  Object? _place, _size, _image, _key;
  Map<String, String> _errors = {};
  String? _problem;
  bool _advanced = false;

  CloudProvider get _p => widget.provider;
  CloudCatalog get _c => widget.catalog;

  CloudSize? get _chosenSize => _c.sizes.where((s) => s.id == _size).firstOrNull;
  Iterable<CloudSwitch> get _on => _p.switches.where((s) => _options.switches[s.field] == true);

  /// What the provider charges, in words. Null when the price is not known.
  String? get _price {
    var price = _chosenSize?.priceIn(_place);
    for (final s in _on) {
      if (s.extraPercent != null) price = price?.plusPercent(s.extraPercent!);
    }
    return price?.text;
  }

  /// What is paid on top, for an amount that Coolify does not know.
  String? get _extra {
    final extras = [for (final s in _on) ?s.extraCost];
    return extras.isEmpty ? null : 'plus ${extras.join(' and ')}, which cost extra';
  }

  @override
  void initState() {
    super.initState();
    for (final s in _p.switches) {
      _options.switches[s.field] = s.initial;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _options.dispose();
    super.dispose();
  }

  /// A change can leave a size or image behind that the new place or size doesn't have.
  void _set(VoidCallback change) => setState(() {
    change();
    if (!(_chosenSize?.isIn(_place) ?? true)) _size = null;
    if (!(_c.images.where((i) => i.id == _image).firstOrNull?.fits(_chosenSize, _place) ?? true)) _image = null;
    _errors = {};
  });

  Map<String, String> _check() {
    final name = _name.text.trim();
    return {
      if (_place == null) _p.place.$1: 'Choose one.',
      if (_size == null) _p.size.$1: 'Choose one.',
      if (_image == null) _p.image.$1: 'Choose one.',
      if (_key == null) 'private_key_uuid': 'Choose one.',
      if (name.isNotEmpty && !RegExp(r'^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$').hasMatch(name))
        'name': 'Use only letters, numbers, dots and dashes.',
    };
  }

  Future<void> _create() async {
    final errors = _check();
    setState(() {
      _errors = errors;
      _problem = errors.isEmpty ? null : 'Check the fields marked in red.';
    });
    if (errors.isNotEmpty) return;
    final price = _price, extra = _extra;
    final ok = await confirmAction(
      context,
      title: 'Create this server and pay for it?',
      text:
          '${price == null ? 'Coolify does not know the price${extra == null ? '' : ', $extra'}. Check it at ${_p.label} first.' : '${_p.label} charges your account $price${extra == null ? '' : ', $extra'}. Taxes may be added.'}'
          ' Payment goes on until you delete the server at ${_p.label}.',
      button: 'Create server',
    );
    if (ok == null || !mounted) return;
    if (!await ref.read(appLockProvider.notifier).confirm('Create a paid server') || !mounted) return;
    try {
      final (uuid, message) = await createCloudServer(ref.read(apiProvider), _p, {
        'cloud_provider_token_uuid': widget.tokenUuid,
        _p.place.$1: _place,
        _p.size.$1: _size,
        _p.image.$1: _image,
        'private_key_uuid': _key,
        if (_name.text.trim().isNotEmpty) 'name': _name.text.trim(),
        ..._options.body(),
      });
      if (!mounted) return;
      ref.invalidate(serversProvider);
      toast(context, message ?? 'Created. It can take a few minutes to be ready.', tone: Tone.success);
      uuid == null ? context.go(Routes.servers) : context.pushReplacement(Routes.server(uuid));
    } on ApiException catch (e) {
      if (!mounted) return;
      // The provider may have made the server although no answer came back, and trying again would buy a second one.
      final unsure = const {ApiErrorKind.timeout, ApiErrorKind.offline, ApiErrorKind.server}.contains(e.kind);
      setState(() {
        _errors = e.fieldErrors;
        _problem = [
          e.message,
          for (final x in e.fieldErrors.entries)
            if (!_visibleFields.contains(x.key)) x.value,
          if (unsure) 'The server may have been created anyway. Look at ${_p.label} before you try again.',
        ].join(' ');
      });
    }
  }

  Set<String> get _visibleFields => {_p.place.$1, _p.size.$1, _p.image.$1, 'private_key_uuid', 'name'};

  @override
  Widget build(BuildContext context) {
    final keys = ref.watch(itemsProvider(ItemKind.key));
    final keyList = keyOptions(keys.value ?? const <Json>[]);
    return SectionStack([
      AppSection(
        title: 'Server',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _select(_p.place, _place, [for (final x in _c.places) Option(x.id, x.label)], (v) => _place = v),
            _select(
              _p.size,
              _size,
              [
                for (final x in _c.sizes)
                  if (x.isIn(_place)) Option(x.id, x.label, help: x.about(_place)),
              ],
              (v) => _size = v,
              help: _chosenSize?.specs,
            ),
            _select(_p.image, _image, [
              for (final x in _c.images)
                if (x.fits(_chosenSize, _place)) Option(x.id, x.label),
            ], (v) => _image = v),
            _select(
              ('private_key_uuid', 'Private key'),
              _key,
              keyList,
              (v) => _key = v,
              help: keys.hasError
                  ? errorText(keys.error!)
                  : keys.hasValue && keyList.isEmpty
                  ? 'There is no private key yet. Add one below.'
                  : 'Coolify signs in with this key. It is added to the server.',
            ),
            if (keys.hasValue && keyList.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton('Open private keys', onPressed: () => context.push(Routes.settings('private-keys'))),
              ),
            AppTextField(
              label: 'Server name',
              controller: _name,
              hint: 'my-server',
              help: 'Leave empty for a made-up name.',
              error: _errors['name'],
            ),
          ],
        ),
      ),
      if (_advanced)
        CloudOptionsSection(provider: _p, catalog: _c, options: _options, onChanged: () => setState(() {}))
      else
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            'Advanced options',
            icon: LucideIcons.slidersHorizontal,
            onPressed: () => setState(() => _advanced = true),
          ),
        ),
      AppSection(
        title: 'Price',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _size == null ? 'Choose a ${_p.size.$2.toLowerCase()} to see the price.' : _price ?? 'Not known',
              style: _size == null ? context.t.dim : context.t.title,
            ),
            if (_size != null && _extra != null) Text(_extra!, style: context.t.dim),
            const SizedBox(height: 4),
            Text('${_p.label} bills your account, not Coolify.', style: context.t.caption),
            const SizedBox(height: 10),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Callout(_problem!, tone: Tone.error),
              ),
            AppButton('Create server', kind: ButtonKind.primary, expand: true, onPressed: _create),
          ],
        ),
      ),
    ]);
  }

  Widget _select(
    (String, String) field,
    Object? value,
    List<Option<Object>> options,
    ValueChanged<Object> pick, {
    String? help,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: AppSelect<Object>(
      label: field.$2,
      options: options,
      value: value,
      help: help ?? (options.isEmpty ? 'Nothing to choose from.' : null),
      error: _errors[field.$1],
      onChanged: options.isEmpty ? null : (v) => _set(() => pick(v)),
    ),
  );
}
