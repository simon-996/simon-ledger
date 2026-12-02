#!/bin/bash
set -euo pipefail

APP_NAME="simon_ledger"
APP_PORT=80
HOST_PORT="${HOST_PORT:-18082}"

CONTAINER_NAME="${APP_NAME}-admin"
DOCKER_IMAGE="$CONTAINER_NAME"

BASE_DIR="/apps"
HOME_DIR="$BASE_DIR/$APP_NAME"
APP_DIR="$HOME_DIR/admin"
LOG_DIR="$HOME_DIR/logs"
PACKAGE_FILE="$HOME_DIR/admin.tar.gz"
TMP_DIR=""

mkdir -p "$HOME_DIR" "$LOG_DIR"
LOG_FILE="$LOG_DIR/deployment_admin_log.txt"

require_command() {
  local command_name=$1

  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "Missing required command: $command_name"
    exit 1
  fi
}

cleanup() {
  if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
    rm -rf "$TMP_DIR" || true
  fi
}

on_exit() {
  local status=$?

  if (( status != 0 )); then
    echo "Admin deploy failed with exit code: $status"
  fi

  cleanup
}

container_exists() {
  docker container inspect "$CONTAINER_NAME" >/dev/null 2>&1
}

container_running() {
  [[ "$(docker container inspect -f '{{.State.Running}}' "$CONTAINER_NAME")" == "true" ]]
}

stop_existing_container() {
  if ! container_exists; then
    return
  fi

  if container_running; then
    docker stop "$CONTAINER_NAME"
  fi

  docker rm "$CONTAINER_NAME"
}

trap on_exit EXIT

require_command docker
require_command tar
require_command mktemp
require_command tee

exec > >(tee -a "$LOG_FILE") 2>&1

echo "============================================"
echo "Deployment Admin Start | $(date)"

if [[ ! -f "$PACKAGE_FILE" ]]; then
  echo "Admin archive not found: $PACKAGE_FILE"
  exit 1
fi

echo "Checking Docker service..."
docker info >/dev/null

TMP_DIR=$(mktemp -d "$HOME_DIR/.admin-deploy.XXXXXX")
tar -xzf "$PACKAGE_FILE" -C "$TMP_DIR"

if [[ ! -f "$TMP_DIR/Dockerfile" ]]; then
  echo "Admin archive root must contain Dockerfile"
  exit 1
fi

if [[ ! -f "$TMP_DIR/nginx.conf" ]]; then
  echo "Admin archive root must contain nginx.conf"
  exit 1
fi

if [[ ! -f "$TMP_DIR/dist/index.html" ]]; then
  echo "Admin archive must contain dist/index.html"
  exit 1
fi

echo "Building Admin image: $DOCKER_IMAGE"
docker build -t "$DOCKER_IMAGE" "$TMP_DIR"

echo "Replacing Admin app dir: $APP_DIR"
rm -rf "$APP_DIR"
mv "$TMP_DIR" "$APP_DIR"
TMP_DIR=""

echo "Restarting Admin container: $CONTAINER_NAME"
stop_existing_container
docker run -d \
  -p "$HOST_PORT":"$APP_PORT" \
  --restart always \
  --name "$CONTAINER_NAME" \
  "$DOCKER_IMAGE"

echo "Admin deploy completed. Host port: $HOST_PORT"
