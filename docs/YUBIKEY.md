# YubiKey onboarding guide

This guide replaces your software SSH key with a hardware-backed one generated on
your YubiKey. The private key never leaves the key: every use requires a **touch**
(and optionally a PIN). It covers SSH authentication **and** signing git commits.

OpenSSH has supported FIDO2 security keys out of the box since 8.2 through the key
types `ed25519-sk` and `ecdsa-sk`. On disk you only store the *public* key plus a
small key **handle** (`~/.ssh/id_ed25519_sk`). To authenticate or sign, ssh sends
the handle to the key, and the key — not your computer — performs the private
operation, after confirming your presence.

## Prerequisites

- A YubiKey 5 with **firmware 5.2.3+** (required for `ed25519-sk`).
  Check with `ykman info`. On older firmware, use `-t ecdsa-sk` instead.
- `yubikey-manager` (the `ykman` command).
- OpenSSH client 8.2+ — you have this on any recent OS (`ssh -V`).

On NixOS, everything below is already in this repo (see
[NixOS modules](#nixos-modules-in-this-repo) at the end).

## 1. Check your YubiKey

```console
ykman info
```

You want `FIDO2 ... Enabled` and `Firmware version: 5.2.3+`.

## 2. Set a FIDO2 PIN

```console
ykman fido access change-pin
```

A PIN is required **before** generating a *resident* key (`-O resident`): storing
the credential on the key needs user verification. Skip this and generation fails.

Important: having a PIN set does **not** mean you'll be asked for it every day.
Whether daily use asks for a PIN is decided per credential at generation (see
step 3) — this step just enables the keystore, it doesn't enable per-use PIN.

## 3. Generate your key

```console
# Touch-only (simplest). Press Enter at the passphrase prompt: it would only
# encrypt the handle file, which holds no private key material (that stays on
# the key), so a passphrase protects nothing and just adds a prompt.
ssh-keygen -t ed25519-sk -O resident -C "contact@thomas-bouvier.io"

# Touch + PIN on every use (adds -O verify-required)
ssh-keygen -t ed25519-sk -O resident -O verify-required -C "contact@thomas-bouvier.io"
```

Touch the key when asked. Because a PIN is set, generation also asks for it **once**
(to store the resident credential) — this is normal, and does *not* mean the key
will ask for a PIN at every use.

Result:

- `~/.ssh/id_ed25519_sk` + `~/.ssh/id_ed25519_sk.pub`
- `-O resident` stores the credential on the key, so you can recover it on another
  machine without the original file (see [Recovery](#recovery)).
- Without `-O verify-required`: daily use is **touch only** — the PIN is only
  needed again to recover the key on a new machine.
- With `-O verify-required`: daily use is **touch + PIN**.

## 4. Register it with GitHub

```console
gh ssh-key add ~/.ssh/id_ed25519_sk.pub --title "YubiKey 5C NFC"
```

## 5. Test

```console
ssh -T git@github.com
```

You should get `Hi <user>! You've successfully authenticated, but GitHub does not
provide shell access.` (after a touch / touch+PIN). For any other host, add your
public key the usual way: `ssh-copy-id -i ~/.ssh/id_ed25519_sk.pub <host>`.

## 6. Sign git commits with the YubiKey

Upload the same public key as a **signing** key:

```console
gh ssh-key add ~/.ssh/id_ed25519_sk.pub --type signing --title "YubiKey 5C NFC"
```

With the dotfiles below, git already uses `gpg.format = ssh` with your YubiKey key.
Signing is opt-in per operation (no `signByDefault`):

```console
git commit -S     # touch (+ PIN)
git tag -s v1.0
```

GitHub shows these commits as ✅ **Verified**. Note: without an
`allowed_signers` file, `git verify-commit` cannot verify signatures locally —
GitHub does this server-side using your uploaded signing key.

## Migrating your old key

The dotfiles' SSH config offers the YubiKey **first** and the software key as a
fallback (`identitiesOnly = true` + ordered `identityFile`). While migrating:

- Hosts that know the YubiKey public key → touch, done.
- Hosts that don't → the server rejects the offer and ssh silently falls back to
  your software key — nothing breaks.

Add the public key to each host as you go. Once the YubiKey works everywhere,
remove your software key from the `identityFile` list and delete the old one
from your GitHub settings and hosts' `authorized_keys`, otherwise the YubiKey
is just an unused backup.

To check which key a connection actually used:

```console
ssh -vT git@github.com 2>&1 | grep -E "Offering|accepts"
```

## Using a second (backup) YubiKey

Hardware keys cannot be cloned: the private key is generated *inside* each
YubiKey and never leaves it. A second YubiKey therefore needs its **own**
credential and its own registration on every server you use it with — the
resident recovery trick (`ssh-keygen -K`) only works on the **same device** that
created the credential.

To make both keys usable (daily + backup):

```bash
# Key 1 (daily): default path
ssh-keygen -t ed25519-sk -O resident -C "you@company.io"

# Key 2 (backup): explicit path so it doesn't overwrite key 1's handle file
ssh-keygen -t ed25519-sk -O resident -f ~/.ssh/id_ed25519_sk_backup -C "you@company.io (backup)"
```

Register **both** public keys with distinct titles (`--title "… (daily)"` /
`"(backup)"`) for auth *and* signing, and add both to hosts' `authorized_keys`.

Gotcha: ssh tries `identityFile`s **in order**, but if a server *accepts* the
first listed key and that key's device is absent, ssh fails — it does **not**
fall through to the next key. So don't rely on listing both for automatic
selection. Best practice:

- Keep the **daily** key as the default `identityFile` (from step 3); leave the
  backup out of the default list.
- Use the backup explicitly while the daily key is unavailable:

  ```bash
  ssh -i ~/.ssh/id_ed25519_sk_backup host
  git -c user.signingKey=~/.ssh/id_ed25519_sk_backup.pub commit -S   # sign with the backup
  ```

- If the daily key is lost permanently: promote the backup to the default path
  (`mv ~/.ssh/id_ed25519_sk_backup* ~/.ssh/id_ed25519_sk*`) and remove the lost
  key from your accounts.

If you ever recover both keys onto one machine, give them distinct identifiers
at generation (`-O application=ssh:daily` / `-O application=ssh:backup`) so the
recovered files don't collide.

## Recovery

The private key is on the YubiKey, so the handle file itself is not a secret.
Because you generated a **resident** key, you can re-create the files on any
machine that has the key plugged in:

```console
ssh-keygen -K     # recovered files are named id_ed25519_sk_rk(.pub)
```

Recovery asks for the authenticator PIN from step 2 (plus a touch) — this is the
main case where the PIN is required even for a touch-only key. Its passphrase
prompt is for the recovered handle file only: press Enter again (empty), for the
same reason as in step 3.
