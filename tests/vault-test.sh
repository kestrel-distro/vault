#!/bin/bash

# Round-trip test: build a container from a folder, open it, read it back, close
# it, and confirm the header survives. Needs root (device-mapper) and is skipped
# otherwise, so CI without privileges stays green instead of lying.

set -Eeuo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
root=$(cd -- "$here/.." && pwd)
tmp=$(mktemp -d)
trap 'umount "$tmp/mnt" 2>/dev/null || true; cryptsetup close kestrel-vault-test 2>/dev/null || true; rm -rf "$tmp"' EXIT

if ((EUID != 0)); then
  echo "SKIP: needs root for device-mapper"
  exit 0
fi

mkdir -p "$tmp/src/nested"
echo "hello vault" > "$tmp/src/README.txt"
head -c 4096 /dev/urandom > "$tmp/src/nested/blob.bin"
printf 'test-passphrase-123\n' > "$tmp/pass"

KESTREL_VAULT_PASS_FILE="$tmp/pass" "$root/bin/kestrel-iso-vault" create "$tmp/src" --out "$tmp/vault.img" >/dev/null

# header
cryptsetup luksDump "$tmp/vault.img" | grep -q "KESTREL_VAULT" || { echo "FAIL: label"; exit 1; }

# contents
cryptsetup open --type luks2 --key-file "$tmp/pass" "$tmp/vault.img" kestrel-vault-test
mkdir -p "$tmp/mnt"
mount "/dev/mapper/kestrel-vault-test" "$tmp/mnt"
cmp "$tmp/src/README.txt" "$tmp/mnt/README.txt" || { echo "FAIL: README differs"; exit 1; }
cmp "$tmp/src/nested/blob.bin" "$tmp/mnt/nested/blob.bin" || { echo "FAIL: blob differs"; exit 1; }
umount "$tmp/mnt"
cryptsetup close kestrel-vault-test

# wrong passphrase must fail
if printf 'wrong\n' | cryptsetup open --type luks2 --key-file - "$tmp/vault.img" kestrel-vault-bad 2>/dev/null; then
  echo "FAIL: wrong passphrase opened the volume"; cryptsetup close kestrel-vault-bad 2>/dev/null; exit 1
fi

echo "PASS: build, mount, read back, reject wrong passphrase"
