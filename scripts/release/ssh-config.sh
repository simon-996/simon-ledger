#!/usr/bin/env bash
# Source this in a GitHub Actions step that has the production secrets.
set -euo pipefail
: "${PROD_SSH_KEY:?}" "${PROD_KNOWN_HOSTS:?}" "${RUNNER_TEMP:?}"
umask 077
key_file="$RUNNER_TEMP/ledger-production-key"
host_file="$RUNNER_TEMP/ledger-production-hosts"
printf '%s\n' "$PROD_SSH_KEY" > "$key_file"
printf '%s\n' "$PROD_KNOWN_HOSTS" > "$host_file"
trap 'rm -f -- "$key_file" "$host_file"' EXIT
prod_ssh() {
    ssh -T -F /dev/null -o BatchMode=yes -o ConnectTimeout=12 \
        -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$host_file" \
        -i "$key_file" ledger-ci@simon996.com "$@"
}
