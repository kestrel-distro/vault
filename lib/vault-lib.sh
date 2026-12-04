# Shared definitions for the Kestrel vault tools.
#
# Sourced by kestrel-iso-vault (build side) and kestrel-vault (runtime side) so
# the container's shape is described once: the same label, the same filesystem
# label, the same path on the medium and the same size rule. A mismatch here is
# what would make a vault that builds but never opens.

# Where the container lives on the ISO's ISO9660 filesystem, outside the
# squashfs, so the live system reads it without unpacking the root.
KESTREL_VAULT_ISO_PATH=${KESTREL_VAULT_ISO_PATH:-/kestrel/vault.img}

# LUKS2 metadata label. Runtime auto-detect looks for this label on partitions.
KESTREL_VAULT_LUKS_LABEL=${KESTREL_VAULT_LUKS_LABEL:-KESTREL_VAULT}

# Filesystem label inside the container.
KESTREL_VAULT_FS_LABEL=${KESTREL_VAULT_FS_LABEL:-KESTREL_VAULT_FS}

# Device-mapper name used while building (the runtime uses its own).
KESTREL_VAULT_BUILD_MAPPER=${KESTREL_VAULT_BUILD_MAPPER:-kestrel-vault-build}

# Size rule for the container: the folder, plus 5 %, plus 64 MiB of metadata and
# journal, rounded up to a whole MiB. `--size` overrides it.
kestrel_vault_size_for() {
  local folder="$1" bytes mib
  bytes=$(du -sb --apparent-size "$folder" 2>/dev/null | cut -f1)
  [[ -n ${bytes:-} ]] || bytes=0
  mib=$(( (bytes + bytes / 20 + 64 * 1024 * 1024) / 1048576 ))
  (( mib < 8 )) && mib=8
  printf '%sM\n' "$mib"
}

# Packages the tools need, checked before any prompt so a wizard does not ask for
# a passphrase and then fail on a missing binary.
kestrel_vault_require() {
  local missing=() pkg
  for pkg in "$@"; do
    command -v "$pkg" >/dev/null 2>&1 || missing+=("$pkg")
  done
  ((${#missing[@]} == 0)) && return 0
  printf 'Missing: %s\n' "${missing[*]}" >&2
  printf 'Install with: sudo pacman -S cryptsetup e2fsprogs libisoburn util-linux\n' >&2
  return 1
}

# Read the passphrase without ever placing it on a command line: gum when it can
# prompt, a file for automation, and a plain read when neither is available.
kestrel_vault_read_pass() {
  local p1 p2
  if [[ -n ${KESTREL_VAULT_PASS_FILE:-} ]]; then
    [[ -r $KESTREL_VAULT_PASS_FILE ]] || { echo "Passphrase file not readable: $KESTREL_VAULT_PASS_FILE" >&2; return 1; }
    head -n1 "$KESTREL_VAULT_PASS_FILE"
    return 0
  fi
  if command -v gum >/dev/null 2>&1 && [[ -t 0 ]]; then
    p1=$(gum input --password --header "Vault passphrase")
    p2=$(gum input --password --header "Confirm passphrase")
    [[ $p1 == "$p2" ]] || { echo "Passphrases do not match" >&2; return 1; }
    printf '%s\n' "$p1"
    return 0
  fi
  if [[ -t 0 ]]; then
    read -r -s -p "Vault passphrase: " p1; echo >&2
    read -r -s -p "Confirm: " p2; echo >&2
    [[ $p1 == "$p2" ]] || { echo "Passphrases do not match" >&2; return 1; }
    printf '%s\n' "$p1"
    return 0
  fi
  echo "No terminal and no KESTREL_VAULT_PASS_FILE: cannot read a passphrase" >&2
  return 1
}
