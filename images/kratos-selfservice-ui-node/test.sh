#!/usr/bin/env bash
# The checks the image build cannot run, because they need Docker.
set -euo pipefail
cd "$(dirname "$0")"

# renovate: docker=anchore/grype
GRYPE_VERSION=v0.121.0-debug@sha256:dd3d322f1f0ed0a5b09a26a25433f1c1273f075e2b2aea0078cddb09c0ad9b68
# The Kratos the flows below run against.
# renovate: docker=oryd/kratos
KRATOS_VERSION=v1.3.1@sha256:fe2428f103a6240c064b6ea77d3088610865c55fcebccb30355857eccdc25b4b

# The image comes from the layers of the build that just ran.
docker build -q -t kratos-ui-test . > /dev/null

cleanup() {
  docker rm -f kratos-ui-test kratos-ui-test-kratos > /dev/null 2>&1 || true
  docker network rm kratos-ui-test > /dev/null 2>&1 || true
  rm -rf "${tmp:-}"
}
cleanup
trap cleanup EXIT
tmp=$(mktemp -d)

# 1. No known vulnerability of any severity, in the node binary or in
# node_modules. Shared CI gates OS packages only, and a scratch image has
# none. A finding here means a dependency needs to move in deps.json, or the
# node base has a newer digest.
docker save kratos-ui-test -o "$tmp/image.tar"
chmod -R a+rX "$tmp" # grype runs as a non-root user
docker run --rm -v "$tmp/image.tar:/image.tar:ro" "anchore/grype:${GRYPE_VERSION}" \
  docker-archive:/image.tar -q -o json > "$tmp/grype.json"
jq -r '.matches[] | "\(.vulnerability.severity) \(.vulnerability.id) \(.artifact.name)@\(.artifact.version) fixed in \(.vulnerability.fix.versions | join(","))"' \
  "$tmp/grype.json" >&2
jq -e '.matches | length == 0' "$tmp/grype.json" > /dev/null
echo "grype: zero findings"

# 2. The browser flows, through the UI, against a real Kratos. The UI and
# Kratos share 127.0.0.1 so that one cookie jar serves both, as a browser's
# would on one domain; the ports are fixed because Kratos' config names them.
ui=http://127.0.0.1:4455
kratos=http://127.0.0.1:4433

mkdir "$tmp/kratos"
# shellcheck disable=SC2016 # $id and $schema are JSON Schema's, not shell variables
echo '{"$id":"test","$schema":"http://json-schema.org/draft-07/schema#","type":"object","properties":{"traits":{"type":"object","required":["email"],"additionalProperties":false,"properties":{"email":{"type":"string","format":"email","title":"E-Mail","ory.sh/kratos":{"credentials":{"password":{"identifier":true}},"recovery":{"via":"email"},"verification":{"via":"email"}}}}}}}' \
  > "$tmp/kratos/identity.schema.json"
# Made up per run: nothing here is a credential worth keeping in the repo.
secret() { od -An -N16 -tx1 /dev/urandom | tr -d ' \n'; }
cat > "$tmp/kratos/kratos.yml" << EOF
dsn: memory
serve:
  public: { base_url: "$kratos/" }
  admin: { base_url: "http://kratos:4434/" }
selfservice:
  default_browser_return_url: "$ui/"
  allowed_return_urls: ["$ui"]
  methods: { password: { enabled: true }, code: { enabled: true } }
  flows:
    error: { ui_url: "$ui/error" }
    settings: { ui_url: "$ui/settings" }
    recovery: { enabled: true, ui_url: "$ui/recovery", use: code }
    verification: { enabled: true, ui_url: "$ui/verification", use: code }
    logout: { after: { default_browser_return_url: "$ui/login" } }
    login: { ui_url: "$ui/login" }
    registration:
      ui_url: "$ui/registration"
      after: { password: { hooks: [{ hook: session }] } }
secrets: { cookie: ["$(secret)"], cipher: ["$(secret)"] }
hashers: { algorithm: bcrypt, bcrypt: { cost: 8 } }
identity:
  default_schema_id: default
  schemas: [{ id: default, url: "file:///etc/config/kratos/identity.schema.json" }]
courier: { smtp: { connection_uri: "smtp://test:test@127.0.0.1:1025/?disable_starttls=true" } }
EOF
chmod -R a+rX "$tmp"

docker network create kratos-ui-test > /dev/null
docker run -d --name kratos-ui-test-kratos --network kratos-ui-test --network-alias kratos \
  -p 127.0.0.1:4433:4433 -v "$tmp/kratos:/etc/config/kratos:ro" \
  "oryd/kratos:${KRATOS_VERSION}" serve -c /etc/config/kratos/kratos.yml --dev > /dev/null
# A read-only root, a uid the image does not know and no capabilities: what a
# hardened pod gives it.
docker run -d --name kratos-ui-test --network kratos-ui-test -p 127.0.0.1:4455:3000 \
  --read-only --user 65534:65534 --cap-drop ALL --security-opt no-new-privileges \
  -e KRATOS_PUBLIC_URL=http://kratos:4433 -e KRATOS_ADMIN_URL=http://kratos:4434 \
  -e KRATOS_BROWSER_URL="$kratos" \
  -e COOKIE_SECRET="$(secret)" -e CSRF_COOKIE_SECRET="$(secret)" -e CSRF_COOKIE_NAME=test_csrf \
  -e DANGEROUSLY_DISABLE_SECURE_CSRF_COOKIES=true \
  kratos-ui-test > /dev/null
# From here on a failure shows what the UI logged.
trap 'docker logs --tail 40 kratos-ui-test >&2 || true; cleanup' EXIT
for url in "$kratos/health/ready" "$ui/health/ready"; do
  for _ in $(seq 60); do
    curl -fsS -o /dev/null "$url" 2> /dev/null && break
    sleep 1
  done
  curl -fsS -o /dev/null "$url"
done
curl -fsS -o /dev/null "$ui/health/alive"

jar=$tmp/cookies
email="test-$RANDOM@example.com"
password="Correct-Horse-Battery-$RANDOM"
# Follows redirects with the cookie jar; prints the body, then "<status> <final url>".
browse() { curl -sS -L -b "$jar" -c "$jar" -w '\n%{http_code} %{url_effective}' "$@"; }
status() { curl -sS -L -b "$jar" -c "$jar" -o /dev/null -w '%{http_code}' "$@"; }
flow_id() { tail -n 1 | grep -oP 'flow=\K[0-9a-f-]+'; }
csrf() { grep -oP 'name="csrf_token"[^>]*value="\K[^"]+|value="\K[^"]+(?="[^>]*name="csrf_token")' | head -n 1; }
# Fails with the step's name and what came back. The third argument is a glob.
# shellcheck disable=SC2053
expect() { [[ $2 == $3 ]] || {
  echo "FAIL $1: got '$2'" >&2
  exit 1
}; }
logged_in() { curl -fsS -b "$jar" "$kratos/sessions/whoami" | jq -e --arg e "$email" '.identity.traits.email == $e' > /dev/null; }
# Posts a form to Kratos, as the page the UI rendered would.
submit() {
  local page=$1 kind=$2
  shift 2
  browse --data-urlencode "csrf_token=$(csrf <<< "$page")" -d method=password "$@" \
    "$kratos/self-service/$kind?flow=$(flow_id <<< "$page")" | tail -n 1
}

# Registration: UI -> Kratos browser flow -> UI renders it -> POST -> UI home.
page=$(browse "$ui/registration")
expect "registration page" "$(tail -n 1 <<< "$page")" "200 */registration?flow=*"
expect "register" "$(submit "$page" registration --data-urlencode "traits.email=$email" --data-urlencode "password=$password")" "200 */welcome"
logged_in

for p in sessions settings recovery verification welcome; do
  expect "/$p logged in" "$(status "$ui/$p")" 200
done

# Logout the way the UI's own links do it: Kratos' browser logout.
status "$(curl -fsS -b "$jar" "$kratos/self-service/logout/browser" | jq -er .logout_url)" > /dev/null
expect "logged out" "$(curl -sS -b "$jar" -o /dev/null -w '%{http_code}' "$kratos/sessions/whoami")" 401
expect "/settings logged out" "$(browse "$ui/settings" | tail -n 1)" "200 */login?flow=*"

# A wrong password must come back as the login page, not log in and not 5xx:
# the login below proves nothing otherwise.
page=$(browse "$ui/login")
expect "login page" "$(tail -n 1 <<< "$page")" "200 */login?flow=*"
expect "wrong password" "$(submit "$page" login --data-urlencode "identifier=$email" -d password=wrong)" "200 */login?flow=*"
expect "wrong password logs nobody in" "$(curl -sS -b "$jar" -o /dev/null -w '%{http_code}' "$kratos/sessions/whoami")" 401

page=$(browse "$ui/login")
expect "login" "$(submit "$page" login --data-urlencode "identifier=$email" --data-urlencode "password=$password")" "200 */welcome"
logged_in

if docker logs kratos-ui-test 2>&1 | grep -iE '"level":"error"|TypeError|ReferenceError|unhandled' >&2; then
  echo "FAIL the UI logged errors" >&2
  exit 1
fi

trap cleanup EXIT
echo "kratos-selfservice-ui-node on kratos:${KRATOS_VERSION%%@*}: register, logout, login ok"
