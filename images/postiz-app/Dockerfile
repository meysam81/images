# Postiz as upstream ships it, with its Debian packages upgraded and its vite
# removed: upstream installs the packages once per release and never upgrades
# the base it builds on.
# No ARG VERSION: this publishes under upstream's own tag.
FROM ghcr.io/gitroomhq/postiz-app:v2.26.0@sha256:875e61ac5d0ac43c3dec78a78a7032dfb03d9a8c6d4936ebb18adb606cc207c5

# Upstream runs as root and so does this layer; the user is left as it was.
#
# vite is a root devDependency that upstream's `pnpm install` leaves behind.
# Only the browser extension's build and vitest load it; the image runs
# nginx, `next start` and `node dist/...`. vite's dev server, which nothing
# here starts, is what GHSA-p4f5-76q4-ffq7 (CISA KEV) attacks. Drop the rm,
# and test.sh with it, once upstream's lockfile has vite 8.3.7 or newer.
# hadolint ignore=DL3005
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/* \
    && rm -rf node_modules/vite node_modules/vitest \
        node_modules/@vitejs/plugin-react node_modules/@tailwindcss/vite \
        node_modules/.bin/vite node_modules/.bin/vitest
