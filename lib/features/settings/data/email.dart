import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import 'fields.dart';

/// Coolify has one switch per provider, but only one of them sends. The app shows that as one choice,
/// as the website does.
const _provider = 'provider';

String _activeProvider(Json j) => j.boolean('resend_enabled') == true
    ? 'resend'
    : j.boolean('smtp_enabled') == true
    ? 'smtp'
    : 'none';

String providerLabel(Json j) => switch (_activeProvider(j)) {
  'resend' => 'Resend',
  'smtp' => 'SMTP',
  _ => 'Off',
};

/// The saved settings as the form shows them.
Map<String, Object?> emailValues(Json j) => {
  ...j,
  _provider: _activeProvider(j),
  'use_instance_email_settings': j.boolean('use_instance_email_settings'),
};

/// Turns the form's changes into what the API takes, and checks what depends on another field.
Map<String, Object?> emailChanges(Json saved, Map<String, Object?> changes) {
  final before = emailValues(saved), after = {...before, ...changes};
  // What really sends: a team that borrows the system-wide settings doesn't use its own provider.
  Object? sender(Map<String, Object?> v) => v['use_instance_email_settings'] == true ? null : v[_provider];
  final turningOn = sender(before) != sender(after);
  if (sender(after) == 'smtp' && after.str('smtp_username') != null) {
    final newLogin = before.str('smtp_username') == null;
    requireFilled(saved, changes, {'smtp_password': 'Password'}, turningOn: turningOn || newLogin);
  }
  if (sender(after) == 'resend') {
    requireFilled(saved, changes, {'resend_api_key': 'Resend API key'}, turningOn: turningOn);
  }
  final provider = changes[_provider];
  return {
    for (final e in changes.entries)
      if (e.key != _provider) e.key: e.value,
    if (provider != null) ...{'smtp_enabled': provider == 'smtp', 'resend_enabled': provider == 'resend'},
  };
}

/// The provider and its fields. Only those of the chosen provider show. [team] settings can also
/// borrow the system-wide ones.
List<FieldSpec> emailFields(Json j, {required bool team}) {
  bool own(Map<String, Object?> v) => !team || v['use_instance_email_settings'] != true;
  bool smtp(Map<String, Object?> v) => own(v) && v[_provider] == 'smtp';
  bool resend(Map<String, Object?> v) => own(v) && v[_provider] == 'resend';
  bool sends(Map<String, Object?> v) => !team && v[_provider] != 'none';
  return [
    if (team)
      const FieldSpec(
        'use_instance_email_settings',
        'Email service',
        kind: FieldKind.select,
        options: [Option(true, 'Use system-wide settings'), Option(false, 'Use team email settings')],
      ),
    FieldSpec(
      _provider,
      'Email provider',
      kind: FieldKind.select,
      help: 'Only one provider sends email.',
      options: const [Option('none', 'None'), Option('smtp', 'SMTP server'), Option('resend', 'Resend')],
      visibleWhen: own,
    ),
    FieldSpec(
      'smtp_from_name',
      'From name',
      required: true,
      help: 'Name shown in email from this server.',
      visibleWhen: smtp,
    ),
    FieldSpec(
      'smtp_from_address',
      'From address',
      required: true,
      help: 'It must be on a domain that this server can send from.',
      visibleWhen: smtp,
    ),
    FieldSpec('smtp_host', 'Host', required: true, hint: 'smtp.example.com', visibleWhen: smtp),
    FieldSpec('smtp_port', 'Port', kind: FieldKind.number, required: true, hint: '587', visibleWhen: smtp),
    FieldSpec(
      'smtp_encryption',
      'Encryption',
      kind: FieldKind.select,
      required: true,
      options: const [Option('starttls', 'StartTLS'), Option('tls', 'TLS / SSL'), Option('none', 'None')],
      visibleWhen: smtp,
    ),
    FieldSpec(
      'smtp_username',
      'Username',
      help: 'Leave it empty only for a server that does not need a login.',
      visibleWhen: smtp,
    ),
    secretField(j, 'smtp_password', 'Password', help: 'Needed when you enter a username.', visibleWhen: smtp),
    FieldSpec(
      'smtp_timeout',
      'Timeout',
      kind: FieldKind.number,
      help: 'Longest time to deliver an email, in seconds.',
      display: (v) => v == null ? '' : '$v ${v == 1 ? 'second' : 'seconds'}',
      visibleWhen: smtp,
    ),
    FieldSpec(
      'smtp_ehlo_domain',
      'EHLO domain',
      hint: 'coolify.example.com',
      help: 'Full domain sent in the SMTP EHLO command.',
      emptyText: 'System default',
      visibleWhen: smtp,
    ),
    secretField(j, 'resend_api_key', 'Resend API key', required: true, visibleWhen: resend),
    FieldSpec(
      'resend_from_name',
      'From name',
      required: true,
      help: 'Name shown in email from Resend.',
      visibleWhen: resend,
    ),
    FieldSpec(
      'resend_from_address',
      'From address',
      required: true,
      help: 'It must be on a domain verified in Resend.',
      visibleWhen: resend,
    ),
    if (team)
      FieldSpec('smtp_recipients', 'Recipients', help: 'Separate addresses with commas.', visibleWhen: own)
    else ...[
      FieldSpec(
        'notification_from_name',
        'Notification from name',
        help: 'Shown in notification emails to teams that use these settings.',
        emptyText: 'Same as the from name',
        visibleWhen: sends,
      ),
      FieldSpec(
        'notification_from_address',
        'Notification from address',
        help:
            'Used for notification emails. Password resets and invitations still use the from address. '
            'Your provider must allow this address.',
        emptyText: 'Same as the from address',
        visibleWhen: sends,
      ),
    ],
  ];
}
