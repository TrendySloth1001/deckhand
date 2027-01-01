# How the code is put together

Read `docs/PLAN.md` first: its rules apply to every screen.

**Import `ui/ui.dart`** for all components, icons (`LucideIcons`), colours (`context.c`), text styles (`context.t`) and spacing (`Gap`). Never write a colour, a font size or a raw Material button in a feature. If a component is missing, build it in your feature's `widgets/` from the existing tokens.

**A section is a folder** in `lib/features/`:
```
data/<name>.dart        models with fromJson, a repository class that wraps ApiClient, and its providers
screens/…               one file per screen or tab
widgets/…               pieces used by more than one of its screens
routes.dart             its GoRoutes
```
Keep files under about 400 lines and split by what they show.

**Data.** `ref.watch(apiProvider)` gives an `ApiClient` (paths start after `/api/v1`). Read JSON with the helpers in `core/api/json.dart`, which accept missing fields: a token without `read:sensitive` gets fewer of them. Reading providers are `FutureProvider.autoDispose`, with `.family` by uuid. Call `ref.refreshEvery(...)` only where things change by themselves: 3 s for a running deployment or open logs, 15 s for statuses. After a change, `ref.invalidate` what it affects.

**Screens.** `AppPage` with `children` for normal screens, or `body` for logs and long lists. Wrap providers in `AsyncView`, always with `onRetry`, and give lists an `EmptyState` that says what to do next. Pass `onRefresh: () => ref.refresh(provider.future)`.

**Settings** are an `EditableSection` with `FieldSpec`s: read-only rows, and an Edit button that opens the form and sends only what changed. Field keys are the API's own names. Creating uses `showFormSheet(changesOnly: false)` behind a button.

**Actions** go through `runAction(context, …, done: 'Restarting')`. Ask first with `confirmAction` for stop, restart and roll back. Deleting uses `danger: true`, `typeToConfirm: name`, and then `ref.read(appLockProvider.notifier).confirm('Delete …')`.

**Secrets** use `FieldKind.secret` or `DetailRow(secret: true)`. Never put one in a log, an error, a toast, a route or a plain preference.

**Links** between sections use `Routes` in `core/router.dart` with `context.push`. Features don't import each other, except `features/shared_resource/shared_resource.dart`.

**Words** are short and plain: "Restart", not "Initiate restart". Say what happened and what to do.

**Tests** live in `test/features/<name>/` and run against the mock Coolify.

## Running it
```
dart run tool/mock/server.dart
flutter run --dart-define=DECKHAND_NO_LOCK=true
```
Then connect to `http://127.0.0.1:8799` with the token `1|mock-root`. Plain http and the lock bypass only work in debug builds.

## Who owns which page
Pages under `/more/` belong to the section that knows the subject, and are listed in that section's `routes.dart`:
servers: `private-keys`, `cloud-tokens`, `cloud-init`, `destinations` · databases: `storages` · projects: `sources` · shared_resource: `shared-variables`, `tags`, `integration-tokens`, `secret-managers`, `dns` · settings: the hub itself, `appearance`, `connections`, `notifications`, `team`, `email`, `about`.

## Tests
`test/support/app.dart` opens the whole app against the mock Coolify: see `openApp` and `settle`. Uuids in the mock are a name padded with zeros to 24 characters, for example `'appstorefront'.padRight(24, '0')`.
