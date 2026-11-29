#!/usr/bin/env bash
set -Eeuo pipefail

MAILCOW_DIR="/opt/mailcow-dockerized"
MAILCOW_REPO="https://github.com/mailcow/mailcow-dockerized"

fail() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

[[ "${EUID}" -eq 0 ]] || fail "Run with sudo: sudo bash scripts/install-mailcow.sh"

if [[ ! -r /etc/os-release ]]; then
  fail "Cannot identify the Linux distribution. Use a supported Debian/Ubuntu VPS."
fi
# shellcheck disable=SC1091
source /etc/os-release
case "${ID:-}" in
  debian|ubuntu) ;;
  *) fail "This helper supports Debian/Ubuntu only. Follow Mailcow's official guide for other distributions." ;;
esac

command -v git >/dev/null 2>&1 || fail "Install git first (apt update && apt install -y git)."
command -v docker >/dev/null 2>&1 || fail "Install Docker Engine and the Compose plugin first."
docker compose version >/dev/null 2>&1 || fail "Docker Compose plugin is missing. Install the Docker Compose plugin."

if [[ -e "${MAILCOW_DIR}" ]]; then
  fail "${MAILCOW_DIR} already exists. This helper will not overwrite an existing Mailcow installation."
fi

printf 'Enter the fully qualified mail hostname (for example: mail.example.com): '
IFS= read -r mail_hostname
[[ "${mail_hostname}" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?\.[A-Za-z]{2,}$ ]] || fail "That does not look like a valid public hostname."

printf '\nBefore continuing, confirm that:\n'
printf '  - DNS A/PTR records are set for %s and point to this VPS;\n' "${mail_hostname}"
printf '  - required mail ports are allowed by the VPS provider and firewall; and\n'
printf '  - ports 80/443 and Mailcow mail ports are not being used by another service.\n\n'
printf 'Clone Mailcow into %s and generate its configuration? [y/N] ' "${MAILCOW_DIR}"
IFS= read -r answer
[[ "${answer}" =~ ^[Yy]$ ]] || { printf 'Cancelled.\n'; exit 0; }

umask 022
git clone "${MAILCOW_REPO}" "${MAILCOW_DIR}"
cd "${MAILCOW_DIR}"
printf '\nMailcow will now ask for the hostname. Enter: %s\n\n' "${mail_hostname}"
./generate_config.sh

[[ -f mailcow.conf ]] || fail "Mailcow configuration was not generated. Review the output and try again."
chmod 600 mailcow.conf

printf '\nConfiguration created at %s/mailcow.conf (mode 600). It contains server settings; do not commit or share it.\n' "${MAILCOW_DIR}"
printf 'Review it now. Then start Mailcow and download its images? [y/N] '
IFS= read -r answer
if [[ "${answer}" =~ ^[Yy]$ ]]; then
  docker compose pull
  docker compose up -d
  printf '\nMailcow started. Open https://%s/admin and immediately change the initial admin password.\n' "${mail_hostname}"
else
  printf '\nNot started. When ready, run:\n  cd %s && docker compose pull && docker compose up -d\n' "${MAILCOW_DIR}"
fi
