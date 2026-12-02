#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="${PROJECT_ROOT:-$SCRIPT_DIR/simon-ledger-admin}"
REMOTE_USER="${REMOTE_USER:-root}"
REMOTE_HOST="${REMOTE_HOST:-simon996.com}"
REMOTE_DIR="${REMOTE_DIR:-/apps/simon_ledger}"
ARCHIVE_NAME="admin.tar.gz"
RUN_REMOTE_DEPLOY="${RUN_REMOTE_DEPLOY:-true}"
INSTALL_REMOTE_SCRIPT="${INSTALL_REMOTE_SCRIPT:-false}"
SERVER_SCRIPT_SOURCE="${SERVER_SCRIPT_SOURCE:-$SCRIPT_DIR/deploy_admin_server.sh}"
API_BASE_URL="${API_BASE_URL:-https://ledger-api.simon996.com}"

if [[ ! -d "$PROJECT_ROOT" ]]; then
  echo "Project root not found: $PROJECT_ROOT" >&2
  exit 1
fi

if [[ ! -f "$PROJECT_ROOT/Dockerfile" ]]; then
  echo "Dockerfile not found in $PROJECT_ROOT" >&2
  exit 1
fi

if [[ ! -f "$PROJECT_ROOT/nginx.conf" ]]; then
  echo "nginx.conf not found in $PROJECT_ROOT" >&2
  exit 1
fi

if [[ "$INSTALL_REMOTE_SCRIPT" == "true" && ! -f "$SERVER_SCRIPT_SOURCE" ]]; then
  echo "Server deploy script not found: $SERVER_SCRIPT_SOURCE" >&2
  exit 1
fi

cd "$PROJECT_ROOT"

echo "Installing Admin dependencies..."
npm ci

echo "Building Admin web..."
VITE_API_BASE_URL="$API_BASE_URL" npm run build

if [[ ! -f dist/index.html ]]; then
  echo "Expected admin entry not found: dist/index.html" >&2
  exit 1
fi

workdir="$(mktemp -d)"
cleanup() {
  rm -rf "$workdir"
}
trap cleanup EXIT

cp Dockerfile "$workdir/Dockerfile"
cp nginx.conf "$workdir/nginx.conf"
cp -R dist "$workdir/dist"

tar -czf "$PROJECT_ROOT/$ARCHIVE_NAME" -C "$workdir" Dockerfile nginx.conf dist
tar -tzf "$PROJECT_ROOT/$ARCHIVE_NAME" >/dev/null

remote="${REMOTE_USER}@${REMOTE_HOST}"
remote_script="$REMOTE_DIR/scripts/deploy_admin.sh"
remote_archive="$REMOTE_DIR/$ARCHIVE_NAME"
remote_archive_tmp="$remote_archive.tmp"

echo "Uploading $ARCHIVE_NAME to $remote:$REMOTE_DIR ..."
ssh "$remote" "mkdir -p '$REMOTE_DIR/scripts'"
scp "$PROJECT_ROOT/$ARCHIVE_NAME" "$remote:$remote_archive_tmp"
ssh "$remote" "tar -tzf '$remote_archive_tmp' >/dev/null && mv '$remote_archive_tmp' '$remote_archive'"

if [[ "$INSTALL_REMOTE_SCRIPT" == "true" ]]; then
  echo "Installing remote admin deploy script: $remote:$remote_script"
  scp "$SERVER_SCRIPT_SOURCE" "$remote:$remote_script"
  ssh "$remote" "chmod +x '$remote_script'"
fi

if [[ "$RUN_REMOTE_DEPLOY" == "true" ]]; then
  echo "Running remote admin deploy script..."
  ssh "$remote" "'$remote_script'"
fi

echo "Done: $remote:$REMOTE_DIR/$ARCHIVE_NAME"
