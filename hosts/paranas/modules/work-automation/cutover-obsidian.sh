#!/run/current-system/sw/bin/bash
set -euo pipefail

if [[ $# -gt 1 || ( $# -eq 1 && ${1:-} != --switch ) ]]; then
  printf 'Usage: %s [--switch]\n' "${0##*/}" >&2
  exit 2
fi
if (( EUID != 0 )); then
  printf 'Run this script with sudo on the Obsidian server.\n' >&2
  exit 1
fi

vault=/var/lib/obsidian-vault
backup_root=/var/backups/obsidian-vault
if [[ ! -d "$vault" ]]; then
  printf 'Vault mirror is missing: %s\n' "$vault" >&2
  exit 1
fi
if ! systemctl is-active --quiet obsidian-livesync-bridge.service; then
  printf 'Start and sync obsidian-livesync-bridge.service before running the cutover.\n' >&2
  exit 1
fi

install -d -m 0700 "$backup_root"
backup_dir=$(mktemp -d "$backup_root/cutover.XXXXXXXX")
tar -C "${vault%/*}" -cpf "$backup_dir/vault.tar" "${vault##*/}"
printf 'Vault backup saved to %s/vault.tar\n' "$backup_dir"

if [[ ${1:-} == --switch ]]; then
  cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../../.."
  nixos-rebuild switch --flake .#paranas --impure
fi

if [[ $(systemctl show -p LoadState --value obsidian-vault-archive-history.service) != loaded ]]; then
  printf 'Activate the new NixOS configuration first, or rerun with --switch.\n' >&2
  exit 1
fi
if systemctl is-active --quiet work-calendar-meetings.timer work-archive-notes.timer; then
  printf 'The old calendar or archive timer is still active. Check the NixOS switch before continuing.\n' >&2
  exit 1
fi
if ! systemctl is-active --quiet obsidian-livesync-bridge.service; then
  printf 'LiveSync Bridge is inactive after the switch. Start it before continuing.\n' >&2
  exit 1
fi

systemctl start obsidian-vault-seed.service
systemctl start obsidian-vault-archive-history.service
systemctl start work-daily-brief.service
test -s "$vault/Briefing.md"

printf 'Local cutover complete. Confirm the archive and Briefing.md in a fresh vault fetched from CouchDB before resetting your regular clients.\n'
