# Contributing

This repo republishes images: one directory per image, one weekly rebuild for all of them.

## Adding an image

One directory, one file: `images/<name>/Dockerfile`. CI finds it by itself.

- Pin every `FROM` by digest. Renovate moves the pins.
- Upgrade the OS packages in the same layer that installs anything
  (`apk upgrade --no-cache`, `apt-get update && apt-get upgrade -y`), and do
  not pin package versions: the weekly rebuild is how fixes arrive.
- Say which tag it publishes under:
  - An upstream image with patched packages publishes under upstream's own
    tag: the tag of the last `FROM`. Add nothing (see `postiz-app`).
  - Anything else declares `ARG VERSION=<tag>` and a `RUN` that fails the
    build when the software reports another version. Pick a tag the weekly
    rebuild cannot outrun: `rsync` publishes under its minor version, so a
    patch release needs no change. Where the tag follows an upstream image,
    put `# image-version: docker=<image>` on the line above and Renovate moves
    it together with the `FROM` (see `kratos`).
- A check the build cannot run (one that needs Docker) goes in an executable
  `images/<name>/test.sh`. CI runs it after the build and before publishing
  (see `kratos`).
- After its first publish, make the package public once: GitHub creates every
  package private. Package settings, Danger Zone, Change visibility. This
  cannot be undone.

## Working here

```sh
pre-commit install --install-hooks -t pre-commit -t commit-msg
./scripts/matrix.sh   # what CI would build, and under which tag
docker build images/rsync
```
