# Kestrel vault

The portable encrypted payload that ships inside a Kestrel ISO, and the tools
that build it, inject it and open it.

A vault is a **LUKS2 container holding an ext4 filesystem** with the contents of
one folder. It sits at `/kestrel/vault.img` on the ISO's ISO9660 filesystem —
outside the squashfs, so the live system reads it without unpacking the root —
and it can also be injected into an already-built image.

At runtime the container is mounted **read-only**, with a copy-on-write overlay
on top: the session can write, the medium never changes, and everything written
is gone on lock, reboot or removal.

## Tools

| Command | Role |
|---|---|
| `kestrel-vault-wizard` | guided pass: folder → size → passphrase → build → verify |
| `kestrel-iso-vault` | `create`, `add`, `list`, `remove` — the build side |
| `kestrel-vault` | `unlock`, `lock`, `status` — the runtime side |

The wizard, the size rule and the labels come from one place, `lib/vault-lib.sh`,
so the three commands cannot disagree about what a vault is.

## Build a vault

```bash
# guided
kestrel-vault-wizard --folder ~/secret

# straight into an ISO
kestrel-iso-vault add kestrel.iso ~/secret --out kestrel-vault.iso --size 2G

# container only
kestrel-iso-vault create ~/secret --out vault.img
```

`kestrel-iso-make --vault ~/secret` does the same at build time — it builds the
image and then injects the vault, so the image you flash is the one that carries
it.

The default container size is the folder plus 5 % plus 64 MiB. The passphrase is
prompted; for automation set `KESTREL_VAULT_PASS_FILE` to a file containing it,
so it never appears on a command line or in the environment of the tool.

## Open a vault (live system)

```bash
kestrel-vault unlock
kestrel-vault status
kestrel-vault lock
```

`Super + Shift + V` opens the vault panel (`kestrel.vault`). Configuration lives
in `/etc/kestrel/vault.conf`; the unlocked folder is mounted at
`/run/kestrel/vault` and linked into the home directory.

## Relationship to system encryption

This is the payload on the medium. Encrypting an **installed** system is the
installer's LUKS path, a different mechanism with a different threat model.

## Test

```bash
sudo tests/vault-test.sh
```

Builds a container, mounts it, compares the contents byte for byte, and checks
that a wrong passphrase is rejected. Without root it reports `SKIP`.

## Install

```bash
cd packaging && makepkg -si
```
