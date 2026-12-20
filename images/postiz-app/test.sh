#!/usr/bin/env bash
# The checks the image build cannot run, because they need Docker.
set -euo pipefail
cd "$(dirname "$0")"

# The image comes from the layers of the build that just ran.
docker build -q -t postiz-app-test . > /dev/null

# The Dockerfile removes vite (see there). It must be gone from every path,
# and nothing the image runs may load it: an upstream release that starts
# importing it at runtime would crash here, not in the cluster. The extension
# sources, which the image carries but never runs, prove the pattern matches.
docker run --rm -i --entrypoint sh postiz-app-test -s << 'EOF'
set -eu
cd /app
left=$(find / -xdev -path '*/node_modules/vite/package.json' 2> /dev/null)
[ -z "$left" ] || { echo "FAIL vite is still in the image: $left" >&2; exit 1; }
re="(from|import|require)[[:space:]]*\(?[[:space:]]*[\"']vite[\"']"
grep -rqE "$re" apps/extension --include='*.ts' \
  || { echo "FAIL the import pattern no longer matches the extension's vite config" >&2; exit 1; }
if grep -rlE "$re" apps/backend/dist apps/orchestrator/dist apps/frontend/.next/server >&2; then
  echo "FAIL the files above load vite at runtime" >&2
  exit 1
fi
EOF
echo "postiz-app: no vite, and nothing that runs loads it"
