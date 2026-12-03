#!/usr/bin/env bash
# Free, local road routing for Med.ai development: OSRM with OpenStreetMap Bangladesh data.
# Runs inside WSL Ubuntu as root, for example:
#   wsl -d Ubuntu -u root -- bash /mnt/d/med_ai_flutter/backend/tools/osrm_local.sh setup
#   wsl -d Ubuntu -u root -- bash /mnt/d/med_ai_flutter/backend/tools/osrm_local.sh start
# Then start the backend with MEDAI_SOS_SANDBOX_ROUTING_URL=http://127.0.0.1:5000
# Close Chrome and other heavy apps before "setup": the extract step needs the most memory.
set -euo pipefail

PBF=${MEDAI_OSRM_PBF:-/mnt/d/WSL/bangladesh-latest.osm.pbf}
DIR=/var/lib/medai-osrm
IMAGE=${MEDAI_OSRM_IMAGE:-ghcr.io/project-osrm/osrm-backend:latest}
NAME=medai-osrm
LIMIT=${MEDAI_OSRM_MEMORY:-2800m}

docker_ready() {
  command -v docker >/dev/null || { apt-get update -qq && apt-get install -y -qq docker.io curl; }
  docker info >/dev/null 2>&1 || systemctl start docker 2>/dev/null || service docker start
  for _ in $(seq 30); do docker info >/dev/null 2>&1 && return; sleep 1; done
  echo "Docker did not start" >&2; exit 1
}

# Runs one OSRM step with a memory cap and prints its peak memory use.
step() {
  local name=$1; shift
  local peak=0 id
  echo "== $name"
  id=$(docker run -d --memory "$LIMIT" --memory-swap 4g -v "$DIR:/data" "$IMAGE" "$@")
  while [ "$(docker inspect -f '{{.State.Running}}' "$id")" = true ]; do
    local used
    used=$(docker stats --no-stream --format '{{.MemUsage}}' "$id" 2>/dev/null | awk '{print $1}')
    case $used in
      *GiB) used=$(awk -v v="${used%GiB}" 'BEGIN{print int(v*1024)}') ;;
      *MiB) used=$(awk -v v="${used%MiB}" 'BEGIN{print int(v)}') ;;
      *) used=0 ;;
    esac
    [ "$used" -gt "$peak" ] && peak=$used
    sleep 2
  done
  local code
  code=$(docker inspect -f '{{.State.ExitCode}} {{.State.OOMKilled}}' "$id")
  docker logs "$id" 2>&1 | tail -3
  docker rm "$id" >/dev/null
  echo "== $name: exit/oom=$code peak about ${peak} MiB"
  [ "${code%% *}" = 0 ] || { echo "$name failed" >&2; exit 1; }
}

case ${1:-} in
  setup)
    [ -f "$PBF" ] || { echo "Map file not found: $PBF" >&2; exit 1; }
    docker_ready
    mkdir -p "$DIR"
    cp "$PBF" "$DIR/bangladesh-latest.osm.pbf"
    docker pull -q "$IMAGE"
    step extract osrm-extract -p /opt/car.lua /data/bangladesh-latest.osm.pbf
    step partition osrm-partition /data/bangladesh-latest.osrm
    step customize osrm-customize /data/bangladesh-latest.osrm
    rm -f "$DIR/bangladesh-latest.osm.pbf"
    du -sh "$DIR"
    ;;
  start)
    docker_ready
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    docker run -d --name "$NAME" --restart unless-stopped --memory "$LIMIT" \
      -p 127.0.0.1:5000:5000 -v "$DIR:/data" "$IMAGE" \
      osrm-routed --algorithm mld --max-table-size 100 /data/bangladesh-latest.osrm >/dev/null
    for _ in $(seq 60); do
      curl -fs 'http://127.0.0.1:5000/route/v1/driving/90.4125,23.8103;90.3742,23.7461?overview=false' >/dev/null && break
      sleep 1
    done
    curl -fsS 'http://127.0.0.1:5000/route/v1/driving/90.4125,23.8103;90.3742,23.7461?overview=false' | head -c 300; echo
    docker stats --no-stream --format 'running: {{.MemUsage}}' "$NAME"
    ;;
  stop)
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    echo stopped
    ;;
  *)
    echo "usage: $0 setup|start|stop" >&2; exit 2 ;;
esac
