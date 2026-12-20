#!/usr/bin/env bash
# The checks the image build cannot run, because they need Docker.
set -euo pipefail
cd "$(dirname "$0")"

# The image comes from the layers of the build that just ran.
docker build -q -t memos-test . > /dev/null

names=(memos-test-pod memos-test-root)
cleanup() {
  for n in "${names[@]}"; do
    docker rm -f "$n" > /dev/null 2>&1 || true
    docker volume rm "$n" > /dev/null 2>&1 || true
  done
}
cleanup
trap cleanup EXIT

# Memos must open its SQLite store (/healthz pings it) both ways it is
# started: as 10001 on a read-only root with no capabilities, as a hardened
# pod runs it, and as root, where the entrypoint chowns the volume and drops
# to 10001 with su-exec, as upstream's image does by default.
docker run -d --name memos-test-pod -p 127.0.0.1::5230 \
  --read-only --tmpfs /tmp --user 10001:10001 --cap-drop ALL \
  --security-opt no-new-privileges -v memos-test-pod:/var/opt/memos \
  memos-test > /dev/null
docker run -d --name memos-test-root -p 127.0.0.1::5230 \
  --read-only --tmpfs /tmp -v memos-test-root:/var/opt/memos \
  memos-test > /dev/null
# From here on a failure shows what memos logged.
trap 'for n in "${names[@]}"; do docker logs --tail 20 "$n" >&2 || true; done; cleanup' EXIT

for n in "${names[@]}"; do
  url="http://$(docker port "$n" 5230/tcp)/healthz"
  for _ in $(seq 60); do
    curl -fsS -o /dev/null "$url" 2> /dev/null && break
    sleep 1
  done
  curl -fsS -o /dev/null "$url"
done
user=$(docker exec memos-test-root ps -o user= -o comm= | awk '$2 == "memos" { print $1 }')
[[ $user == nonroot ]] || {
  echo "FAIL started as root, memos runs as '$user', not nonroot" >&2
  exit 1
}

trap cleanup EXIT
echo "memos on Alpine $(docker run --rm --entrypoint cat memos-test /etc/alpine-release): healthy as 10001 and from root"
