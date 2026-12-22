# Memos as upstream builds it, on a supported Alpine. Upstream's image runs on
# alpine:3.21, which is end of life: its OS packages get no more fixes
# (usememos/memos#6592 moves it to 3.24 and is not merged). The binary is
# static (CGO_ENABLED=0, netgo, osusergo), so it is copied as upstream built
# it; the Go it compiles in is upstream's to update. Drop this image once an
# upstream release ships on a supported Alpine.

# The upstream release this republishes, and the tag it is published under.
# image-version: docker=ghcr.io/usememos/memos
ARG VERSION=26.11.3

FROM ghcr.io/usememos/memos:26.11.3@sha256:544d36b5f2a0747addb16e320bd601fddf626e29d71ddcbd371c3443c2636274 AS upstream

FROM alpine:3.24.1@sha256:28bd5fe8b56d1bd048e5babf5b10710ebe0bae67db86916198a6eec434943f8b

# A failing command before a pipe must fail the build. Never `grep -q` under
# pipefail: it exits at the first match and the writer dies of SIGPIPE.
SHELL ["/bin/ash", "-o", "pipefail", "-c"]

ARG VERSION

# Upstream's runtime packages, user and directories, so its entrypoint works
# as it does there and the data volume keeps its owner.
# hadolint ignore=DL3018
RUN apk upgrade --no-cache \
    && apk add --no-cache ca-certificates su-exec tzdata \
    && addgroup -g 10001 -S nonroot \
    && adduser -u 10001 -S -G nonroot -h /var/opt/memos nonroot \
    && install -d -o nonroot -g nonroot /var/opt/memos

COPY --from=upstream /usr/local/memos/ /usr/local/memos/

RUN /usr/local/memos/memos version | grep -x "${VERSION}" > /dev/null

# No USER, as upstream: started as root, the entrypoint fixes the data
# volume's owner and drops to 10001; started as 10001, it runs memos directly.
WORKDIR /var/opt/memos
VOLUME /var/opt/memos
ENV TZ="UTC" \
    MEMOS_PORT="5230"
EXPOSE 5230
ENTRYPOINT ["/usr/local/memos/entrypoint.sh", "/usr/local/memos/memos"]
