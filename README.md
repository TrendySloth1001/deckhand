<img src="docs/icon.png" width="72" alt="">

# Deckhand

Watch and control your own [Coolify](https://coolify.io) from your phone. Built with Flutter for iPhone and Android, phones and tablets.

> **Not ready for real servers yet.** This is source code under development. It hasn't had an independent security review, and it has only been tested against a pretend Coolify. Don't connect it to a server you care about.

Deckhand is an unofficial project. It is not made by, or affiliated with, Coolify or coolLabs.

![Home, all apps, an application and its logs, with made-up data](docs/screens/overview.png)

## What it does

- **Ask** (optional): a chat with Claude about your apps and servers. It reads logs, deployments and server facts through a fixed list of checks, and shows the lines that prove its answer. Actions and a short list of SSH commands are off until you turn them on, and each change waits for your fingerprint. It needs your own Claude API key, and what it reads goes to Anthropic after likely secrets are hidden on the phone.
- **Home:** whether everything runs, what needs attention, your favourite apps, servers and recent activity
- **Apps:** every app of every project on one page. Hold one to deploy, restart or open its logs
- **Deploy from GitHub:** pick a repository and branch, set a domain, and follow the deployment
- **Projects, applications, databases and services:** deploy, start, stop, restart, roll back, edit settings, variables, storage, backups and scheduled tasks
- **Deployments and logs,** live, with errors in colour, filters, full screen and pinch to zoom
- **Servers:** proxy, cleanup, security, destinations, and live graphs of processor, memory, disk and network use
- **Terminal** on a server, or in the containers of an app in one tap. Full screen, and pinch to zoom
- **Logos** of your apps, or else of what they are made with, and of databases and services
- **Keys, notifications, storages, sources, tags and team**
- **Ten colours** in light, dark and black, or your own colour

Settings always open as plain details. Editing happens behind an Edit button.

## How it connects

- **API token.** Deckhand talks straight to your Coolify with a token you create there. There is no Deckhand server in between, and no tracking.
- **SSH, for the terminal and live usage.** Coolify's API offers neither. The phone makes its own key, which you can replace at any time, and you allow it on your server if you want these features.
- **Your apps' websites,** only to show their logos.
- **ipwho.is,** only when you tap Find location on a server's System page.
- **The Claude API,** only if you set up Ask, and only when you ask something.
- Tokens and keys are kept in the phone's Keychain or Keystore. The app opens with a fingerprint, face or PIN.

Some things are only possible on Coolify's website, such as creating API tokens, sign-in providers, and updating Coolify itself.

## Try it without a Coolify

You need Flutter 3.38 or newer.

```
flutter pub get
dart run tool/mock/server.dart
flutter run --dart-define=DECKHAND_NO_LOCK=true
```

Connect to `http://127.0.0.1:8799` with the token `1|mock-root`. On an Android emulator use `http://10.0.2.2:8799`. All the data is made up. Plain http and skipping the lock only work in debug builds.

If the iPhone simulator build fails over processor types, use `tool/run_ios.sh <simulator id>`.

## Working on it

- [The plan and the rules every screen follows](docs/PLAN.md)
- [How the code is put together](docs/CONTRIBUTING.md)
- [Security](SECURITY.md)

## Licence

[Apache 2.0](LICENSE). The look follows Coolify, which is also Apache 2.0. The Geist fonts are under the [SIL Open Font License](assets/fonts/OFL.txt).

Technology logos are from [Devicon](https://devicon.dev) (MIT). All logos belong to their owners.
