#!/usr/bin/env bash
set -euo pipefail

release_dir=${LEDGER_RELEASE_DIR:-/apps/simon_ledger/production-ci}
app_dir=${LEDGER_APP_DIR:-/apps/simon_ledger}
health_attempts=${LEDGER_HEALTH_ATTEMPTS:-45}
command=${SSH_ORIGINAL_COMMAND:-}
action=
service=
revision=
digest=
run_number=

fail() { printf '%s\n' "$*" >&2; exit 1; }

if [[ "$command" == status || "$command" == probe ]]; then
    action=$command
elif [[ "$command" =~ ^claim\ ([1-9][0-9]{0,11})\ ([0-9a-f]{40}|-)$ ]]; then
    action=claim
    run_number=${BASH_REMATCH[1]}
    revision=${BASH_REMATCH[2]}
elif [[ "$command" =~ ^commit\ ([0-9a-f]{40})\ ([1-9][0-9]{0,11})$ ]]; then
    action=commit
    revision=${BASH_REMATCH[1]}
    run_number=${BASH_REMATCH[2]}
elif [[ "$command" =~ ^deploy\ (api|admin|web)\ ([0-9a-f]{40})\ ([0-9a-f]{64})\ ([1-9][0-9]{0,11})$ ]]; then
    action=deploy
    service=${BASH_REMATCH[1]}
    revision=${BASH_REMATCH[2]}
    digest=${BASH_REMATCH[3]}
    run_number=${BASH_REMATCH[4]}
elif [[ "$command" =~ ^rollback\ (api|admin|web)\ ([1-9][0-9]{0,11})$ ]]; then
    action=rollback
    service=${BASH_REMATCH[1]}
    run_number=${BASH_REMATCH[2]}
else
    fail 'Unsupported production command.'
fi

umask 077
exec 9>"$release_dir/lock"
flock -w 60 9

exists() { docker container inspect "$1" >/dev/null 2>&1; }

service_port() {
    case "$1" in
        api) echo 18080 ;;
        web) echo 18081 ;;
        admin) echo 18082 ;;
    esac
}

health() {
    local target=$1 base body
    base="http://127.0.0.1:$(service_port "$target")"
    case "$target" in
        api)
            body=$(curl -fsS --max-time 3 "$base/health") &&
                [[ "$body" == *'"status":"up"'* && "$body" == *'"code":0'* ]]
            ;;
        admin)
            body=$(curl -fsS --max-time 3 "$base/") && [[ "$body" == *'<html'* ]]
            ;;
        web)
            curl -fsS --max-time 3 -o /dev/null "$base/build-version.txt" &&
                curl -fsS --max-time 3 -o /dev/null "$base/.well-known/assetlinks.json"
            ;;
    esac
}

read -r current < "$release_dir/revision"
[[ "$current" =~ ^[0-9a-f]{40}$ ]] || fail 'The release baseline is invalid.'
claimed=0
if [[ -f "$release_dir/run_number" ]]; then
    read -r claimed < "$release_dir/run_number"
    [[ "$claimed" =~ ^[1-9][0-9]{0,11}$ ]] || fail 'The release run number is invalid.'
fi

case "$action" in
    status)
        dirty=
        for target in api admin web; do
            if [[ -e "$release_dir/$target.dirty" ]]; then
                dirty="$dirty,\"$target\""
            fi
        done
        printf '{"base":"%s","dirty":[%s]}\n' "$current" "${dirty#,}"
        exit
        ;;
    claim)
        (( run_number >= claimed )) || fail 'A newer workflow has already claimed production.'
        [[ "$revision" == - || "$revision" == "$current" ]] ||
            fail 'Production changed after planning. Rerun the entire workflow.'
        printf '%s\n' "$run_number" > "$release_dir/run_number.next"
        mv -f -- "$release_dir/run_number.next" "$release_dir/run_number"
        exit
        ;;
    commit)
        [[ "$run_number" == "$claimed" ]] || fail 'This workflow no longer owns production.'
        printf '%s\n' "$revision" > "$release_dir/revision.next"
        mv -f -- "$release_dir/revision.next" "$release_dir/revision"
        rm -f -- "$release_dir/api.dirty" "$release_dir/admin.dirty" "$release_dir/web.dirty"
        exit
        ;;
    probe)
        for target in api admin web; do
            health "$target" || fail "Current $target health check failed."
            printf '%s healthy\n' "$target"
        done
        exit
        ;;
esac

[[ "$run_number" == "$claimed" ]] || fail 'This workflow no longer owns production.'
name="simon_ledger-$service"
previous="$name-ci-previous"
displaced="$name-ci-displaced"
exists "$displaced" && fail "Incomplete prior rollout. Inspect $displaced before retrying."
exists "$name" || fail "Expected current container $name."
upload=
restore=false
candidate=false

finish() {
    local status=$?
    trap - EXIT
    if [[ "$restore" == true ]]; then
        if [[ "$candidate" == true ]] && exists "$displaced" && exists "$name"; then
            if [[ "$action" == rollback ]]; then
                docker stop "$name" >/dev/null 2>&1 || true
                docker rename "$name" "$previous" || echo "Failed to restore the rollback slot." >&2
            else
                docker rm -f "$name" >/dev/null || echo "Failed to remove the unhealthy container." >&2
            fi
        fi
        if exists "$displaced"; then
            docker rename "$displaced" "$name" &&
                docker start "$name" >/dev/null || echo "Could not restore $displaced automatically." >&2
        else
            docker start "$name" >/dev/null || echo "Could not restart $name automatically." >&2
        fi
    fi
    [[ -z "$upload" ]] || rm -f -- "$upload"
    exit "$status"
}
trap finish EXIT
trap 'exit 129' HUP
trap 'exit 143' TERM

if [[ "$action" == deploy ]]; then
    image="simon-ledger-ci-$service:$revision"
    upload=$(mktemp "$release_dir/image.XXXXXX")
    timeout 300 cat > "$upload"
    actual=$(sha256sum "$upload")
    [[ "${actual%% *}" == "$digest" ]] || fail 'Uploaded image checksum mismatch.'
    docker load -i "$upload"
    [[ "$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$image")" == "$revision" ]] ||
        fail 'The image revision does not match the release.'
    image_id=$(docker image inspect -f '{{.Id}}' "$image")
    if [[ "$(docker container inspect -f '{{.Image}}' "$name")" == "$image_id" ]] && health "$service"; then
        printf 'The current %s already uses this revision.\n' "$service"
        exit
    fi
    runtime=()
    port=$(service_port "$service")
    container_port=80
    if [[ "$service" == api ]]; then
        read -r api_config < "$release_dir/api-config-path"
        [[ "$api_config" == /* && -f "$api_config" && -r "$app_dir/secrets/api.env" ]] ||
            fail 'Production API is missing its external Spring configuration or environment file.'
        docker run --rm --entrypoint sh \
            -v "$app_dir/logs:/logs" -v "$api_config:/app/config/application-prod.yml:ro" \
            "$image" -c 'test -w /logs && test -r /app/config/application-prod.yml'
        runtime=(--env-file "$app_dir/secrets/api.env" -v "$app_dir/logs:/logs"
            -v "$api_config:/app/config/application-prod.yml:ro")
        container_port=18080
    fi
else
    exists "$previous" || fail "No retained previous $service container."
fi

touch "$release_dir/$service.dirty"
docker update --restart unless-stopped "$name"
restore=true
docker stop "$name"
docker rename "$name" "$displaced"
candidate=true
if [[ "$action" == deploy ]]; then
    docker run -d --restart unless-stopped --name "$name" -p "$port:$container_port" "${runtime[@]}" "$image"
else
    docker rename "$previous" "$name"
    docker start "$name"
fi

healthy=false
for ((attempt=1; attempt<=health_attempts; attempt++)); do
    if [[ "$(docker container inspect -f '{{.State.Running}}' "$name")" == true ]] && health "$service"; then
        healthy=true
        break
    fi
    if (( attempt < health_attempts )); then sleep 2; fi
done
[[ "$healthy" == true ]] || fail "$service did not pass its health check. Restoring the previous container."

old_image=
if exists "$previous"; then
    old_image=$(docker container inspect -f '{{.Config.Image}}' "$previous")
    docker rm "$previous"
fi
docker rename "$displaced" "$previous"
restore=false
if [[ "$old_image" =~ ^simon-ledger-ci-(api|admin|web):[0-9a-f]{40}$ ]]; then
    docker image rm "$old_image" || true
fi
printf '%s is healthy. The preceding container is retained for rollback.\n' "$service"
