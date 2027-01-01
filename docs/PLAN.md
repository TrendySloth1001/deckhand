# Deckhand: build plan

A phone app to monitor and control a self-hosted Coolify, with the same structure and components as Coolify's website.
Working name; unofficial. Coolify's name and logo are only used to say what the app connects to.

## Rules that every screen follows
1. **Details first.** Nothing opens as a form. Settings are read-only rows in a section, with an Edit button that opens the form. Creating something starts from a button.
2. **Coolify's design language.** Geist and Geist Mono; neutral greys; 1 px hairline borders, no shadows on cards; 10 px card radius, 6 px controls; 14 px section titles, 13 px body, 11 px captions; status is a 6 px dot with text, never a coloured pill.
3. **Every theme.** Colours come only from `context.c`. Ten accents, each in light and dark, plus custom.
4. **Responsive.** Bottom bar on phones, rail from 720 px, two columns from 1000 px. Nothing overflows at 320 px or at 200% text.
5. **Every request has four states:** loading skeleton, error with Retry, empty, data. Pull to refresh everywhere.
6. **Risky actions confirm.** Deleting asks for the name to be typed. Stop, restart and roll back ask once.
7. **Secrets stay hidden** until tapped, are never logged, and are never put in an error message.
8. Plain, short wording. No fake data in the app, no "coming soon".

## Structure
```
lib/
  main.dart, app.dart
  core/       api, auth, lock, ssh, theme, router, storage, format
  ui/         the component kit (one import: ui/ui.dart)
  features/   one folder per section: data/ (repository, providers), screens/, widgets/
tool/mock/    a pretend Coolify for development and tests, with made-up data
```
A feature may import `core`, `ui`, and `features/shared_resource`. Features don't import each other; they link by route.

## Stages
- [x] 1. Foundation: theme, components, API client, sign-in, app lock, router, contracts
- [x] 2. Mock Coolify server
- [x] 3. Sections, built in parallel
  - [x] Dashboard, deployments, search, audit log
  - [x] Projects, environments, creating resources
  - [x] Applications
  - [x] Databases and backups
  - [x] Services
  - [x] Servers
  - [x] Terminal, SSH keys, live usage
  - [x] Shared resource sections: variables, storage, tasks, logs, tags, DNS, security, danger zone
  - [x] Settings: keys, notifications, storage, sources, shared variables, team, email, appearance
- [x] 4. Whole-app checks: analyzer, tests, API coverage against openapi.yaml
- [x] 5. Reviews: security, correctness against the API, design and accessibility; fix what they find (one round; the fixes were not reviewed again by a second person)
- [ ] 6. Run on the iPhone simulator (main), then a shorter Android check: light, dark, small, large; fix (iPhone simulator: main paths, lock, terminal; Android: installs and opens, still to be walked through)
- [x] 7. README, licence, secret scan, publish

## Not possible through Coolify's API (handled another way, or left out)
- `GET /servers/import/check` and `POST /servers/import` are called by the other Coolify during a transfer, so the app doesn't use them.
- Email and password sign-in: the app uses an API token.
- The web terminal: the app connects over SSH.
- Usage graphs: read over SSH.
- API tokens, OAuth settings, instance updates and two-step login: open the website.

## Before anyone else uses it
An independent security review, and a test against a real Coolify with throwaway resources.
