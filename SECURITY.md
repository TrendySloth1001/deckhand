# Security

Deckhand holds a token, and optionally an SSH key, that can control your servers.

**Status:** no independent security review yet. Don't use it with servers you care about.

## What it does to protect them
- Keeps tokens and keys only in the phone's Keychain or Keystore, and out of backups.
- Opens locked, and locks again after a minute away. Asks again before showing a secret, deleting something or opening a shell.
- Talks to Coolify over https only, and doesn't follow redirects, so the token can't be sent to another address.
- Checks each server's SSH fingerprint with you the first time, and refuses to connect if it changes.
- Hides its screen in the app switcher.

## What you should do
- Give it a token with only the permissions you need, never `root`.
- Turn on two-step login in Coolify.
- If you lose the phone, delete the token in Coolify, and remove the phone's key from `~/.ssh/authorized_keys`.

## Reporting a problem
Please use **Report a vulnerability** under this repository's Security tab rather than a public issue.
