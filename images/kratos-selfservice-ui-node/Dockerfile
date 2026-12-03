# Ory's reference self-service UI for Kratos, built from upstream's release
# source into a scratch image: the node binary, the libraries it links
# against and the app, with no shell, no npm and no package database.
# Upstream's own image is built once per release on a Node that has since
# gone end of life. The source is not patched: deps.json moves the
# dependencies that carry its security fixes, and test.sh walks the login and
# registration flows against a real Kratos before anything is published.

# The upstream release this is built from, and the tag it is published under.
# A tag can be moved: the commit is what is built. That check is also this
# image's version check: scratch has no shell to run one in, and the app
# reports its npm version, not the release tag.
# image-version: github-tags=ory/kratos-selfservice-ui-node
ARG VERSION=v26.2.0
ARG COMMIT=7cdf7dde65a9c97b354a9b3dd07ac0ccde86d125

# Runs on the build machine's own architecture: the app is JavaScript, so
# nothing here needs emulation (an emulated `npm install` takes minutes and
# drops connections).
FROM --platform=$BUILDPLATFORM node:24-alpine@sha256:da569d43a16b0fb87cfd57abdbf55e8bf7175a19683ebca4328bbddb68061a4c AS build

SHELL ["/bin/ash", "-o", "pipefail", "-c"]

# hadolint ignore=DL3018
RUN apk add --no-cache git

ARG VERSION
ARG COMMIT

WORKDIR /usr/src/app
RUN git init -q . \
    && git remote add origin https://github.com/ory/kratos-selfservice-ui-node.git \
    && git fetch -q --depth 1 origin "refs/tags/${VERSION}" \
    && test "$(git rev-parse 'FETCH_HEAD^{commit}')" = "${COMMIT}" \
    && git checkout -q FETCH_HEAD

COPY deps.json /deps.json

# Upstream pins its direct dependencies exactly and deps.json pins the ones
# that need to move, so dropping the lockfile only lets the transitive ones
# resolve to their newest in-range release: that is how their fixes arrive
# with each rebuild. A release that breaks the build or test.sh publishes
# nothing, and the last image stays.
RUN node -e 'const fs = require("fs"); \
        const pkg = JSON.parse(fs.readFileSync("package.json")); \
        const deps = JSON.parse(fs.readFileSync("/deps.json")); \
        Object.assign(pkg.dependencies, deps.dependencies); \
        pkg.overrides = deps.overrides; \
        fs.writeFileSync("package.json", JSON.stringify(pkg, null, 2) + "\n");' \
    && rm package-lock.json \
    && npm install --fetch-timeout=600000 \
    && npm run build \
    && npm prune --omit=dev

# This stage's node_modules is copied into every platform's image, which is
# only right while it holds no compiled addon. One appearing fails the build
# by name.
RUN ! find node_modules -name '*.node' | grep .

# The target platform's node binary and the shared libraries it links against
# (musl, libstdc++, libgcc_s).
FROM node:24-alpine@sha256:da569d43a16b0fb87cfd57abdbf55e8bf7175a19683ebca4328bbddb68061a4c AS runtime

SHELL ["/bin/ash", "-o", "pipefail", "-c"]

RUN apk upgrade --no-cache \
    && mkdir -p /rootfs/usr/local/bin \
    && cp /usr/local/bin/node /rootfs/usr/local/bin/ \
    && ldd /usr/local/bin/node \
        | awk '$2 == "=>" { print $3 } $1 ~ /^\// { print $1 }' \
        | sort -u \
        | while read -r lib; do mkdir -p "/rootfs$(dirname "$lib")" && cp -L "$lib" "/rootfs$lib"; done

FROM scratch

COPY --from=runtime /rootfs/ /

WORKDIR /usr/src/app

# Static files are served relative to the working directory.
COPY --from=build /usr/src/app/package.json ./
COPY --from=build /usr/src/app/lib ./lib
COPY --from=build /usr/src/app/views ./views
COPY --from=build /usr/src/app/public ./public
COPY --from=build /usr/src/app/node_modules ./node_modules

USER 10000:10000

ENV NODE_ENV=production \
    PORT=3000
EXPOSE 3000

ENTRYPOINT ["/usr/local/bin/node", "lib/index.js"]
