# Security

Deckhand holds a token, and optionally an SSH key, that can control your servers.

**Status:** checked twice by its makers, last on 2 January 2027, with the help of AI. No independent security review yet. Don't use it with servers you care about.

## What it does to protect them
- Keeps tokens and keys only in the phone's Keychain or Keystore, and out of backups.
- Opens locked, and locks again after a minute away, by a clock that changing the phone's date doesn't affect.
- Asks who you are before showing a secret, deleting something, opening a database to the internet or opening a shell. An answer counts for two minutes, as long as you stay in the app. Unlocking doesn't count as an answer.
- Marks copied passwords as sensitive, and keeps them off your other devices. On iPhone they leave the clipboard after a minute. On Android they leave it after a minute too, but if you are in another app then, only when you open Deckhand again.
- Deletes the files it makes to share a log when sharing ends. What is left over, such as a backup picked for a restore, goes at the next start and when you sign out. These files aren't encrypted by the app.
- Talks to Coolify over https only, and doesn't follow redirects, so the token can't be sent to another address.
- Reads the logos of your apps straight from their own websites, over https, without your token or cookies. Those sites see a visit from your phone, as with a browser. No other service is asked.
- Checks each server's SSH fingerprint with you the first time, and refuses to connect if it changes.
- Hides its screen in the app switcher, and on Android 12 and later keeps other apps from drawing over its buttons.
- Ask is off until you add a key. It hides likely passwords, codes and personal details before anything is sent, which can miss some. What it may change is off until you turn it on, comes from a fixed list, and waits for your fingerprint or PIN each time.
- Deletes its SSH key when you sign out of the last Coolify. Your servers still list the public half, so Deckhand remembers which ones and shows the command that removes it, until you say it is done.

## What you should do
- Give it a token with only the permissions you need, never `root`.
- Turn on two-step login in Coolify.
- If you lose the phone, delete the token in Coolify, and remove the phone's key from `~/.ssh/authorized_keys` on every server.
- If you think the phone's SSH key was copied, use **Replace** in the SSH settings of any server, and remove the old key as shown there.

## Reporting a problem
Please use **Report a vulnerability** under this repository's Security tab rather than a public issue.
