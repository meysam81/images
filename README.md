<h1 align="center">images</h1>

<p align="center"><strong>Container images for software whose upstream image is stale, sits on an end-of-life base or does not exist, rebuilt every week on patched bases. Nothing changes in the upstream program.</strong></p>

<p align="center">
  <a href="https://github.com/meysam81/images/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/meysam81/images/ci.yml?branch=main&label=CI&logo=githubactions&logoColor=white&style=flat-square"></a>
  <a href="https://developer.mend.io/github/meysam81/images"><img alt="Renovate" src="https://img.shields.io/badge/renovate-enabled-1f8b4c?logo=renovatebot&logoColor=white&style=flat-square"></a>
  <br>
  <a href="#what-ci-checks"><img alt="Rebuilt weekly" src="https://img.shields.io/badge/rebuilt-every%20week-2ea44f?logo=githubactions&logoColor=white&style=flat-square"></a>
  <a href="#using-one"><img alt="Signed with cosign" src="https://img.shields.io/badge/signed-cosign-4a5568?logo=sigstore&logoColor=white&style=flat-square"></a>
  <a href="#what-ci-checks"><img alt="Architectures" src="https://img.shields.io/badge/arch-amd64%20%7C%20arm64-0db7ed?logo=docker&logoColor=white&style=flat-square"></a>
</p>

Container images we publish because upstream's are not good enough to run:
either the software has no small image of its own, or upstream's image sits on
a base that is stale or end of life, or its binary is compiled once per
release and keeps that day's Go and modules. Nothing here changes an upstream
program's code. A change to the code belongs in a fork of that project.

Every image is rebuilt from scratch and republished every Sunday night (22:00 UTC), and on
every push to `main`. The rebuild is the patch: it reruns the OS package
upgrade, so a fix the distribution has shipped lands within a week without
anyone touching this repo. For a fix that cannot wait, run the `ci` workflow
by hand.

| Image                                                | What it is                                                                                                                                        |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ghcr.io/meysam81/images/rsync`                      | rsync on Alpine and nothing else: no curl, no ssh client                                                                                          |
| `ghcr.io/meysam81/images/memos`                      | Memos as upstream builds it, its binary unchanged, on a supported Alpine (upstream's runtime base is end of life)                                 |
| `ghcr.io/meysam81/images/kratos`                     | Ory Kratos compiled from upstream's release source with a current Go and current security-relevant modules, SQLite included                       |
| `ghcr.io/meysam81/images/kratos-selfservice-ui-node` | Ory's reference self-service UI for Kratos, built from upstream's release source into a scratch image on a current Node with current dependencies |
| `ghcr.io/meysam81/images/postiz-app`                 | Postiz as upstream ships it, with its Debian packages upgraded and its unused vite removed                                                        |

`postiz-app` redistributes [Postiz](https://github.com/gitroomhq/postiz-app)
(AGPL-3.0) unchanged apart from its OS packages and the removal of vite, a
build tool it never runs; its source is upstream's, at the tag the image
carries.

`memos` redistributes [Memos](https://github.com/usememos/memos) (MIT): upstream's
binary and entrypoint, unchanged, on a newer Alpine.

## Using one

Images are public and need no token. A tag moves with each rebuild, so pin the
digest beside it and let Renovate propose the next one:

```yaml
image: ghcr.io/meysam81/images/rsync:<tag>@sha256:<digest>
```

Each one is signed by this repo's workflow and carries an SBOM and SLSA
provenance:

```sh
cosign verify ghcr.io/meysam81/images/rsync:<tag> \
  --certificate-identity-regexp '^https://github.com/meysam81/images/' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## What CI checks

- A pull request builds every image and fails if an OS package is missing a
  high or critical fix that exists. That is the part this repo controls. What
  an upstream binary compiles in (a Go module, a bundled tool) is not gated:
  only upstream, or a fork that rebuilds from source, can fix it.
- `kratos` is compiled from source, so its build also runs upstream's unit
  tests against the modules it bumps, and its `test.sh` migrates a Postgres
  database with the built image and logs in through it (upstream's tests run
  on SQLite); a failure publishes nothing.
- `memos`' `test.sh` starts the image both ways it can be started (as 10001 on
  a read-only root, and as root through its entrypoint) and waits for
  `/healthz`, which pings its SQLite store.
- `kratos-selfservice-ui-node` is built from source too, with the dependency
  versions in its `deps.json`. It is a scratch image, so it has no OS package
  for the gate above to check: its `test.sh` fails on any known vulnerability
  of any severity (Grype), in the node binary or in `node_modules`, then
  registers and logs in through the UI against a real Kratos.
- `postiz-app`'s `test.sh` fails if vite is back in the image, or if anything
  the image runs imports it.
- `main`, the weekly schedule and manual runs do the same, then publish for
  `linux/amd64` and `linux/arm64`, sign with cosign and attach the SBOM and
  provenance.
- Every run scans for secrets (gitleaks) and lints the workflows (actionlint,
  zizmor) and the Dockerfiles (hadolint).

Adding an image and working on the repo are in [CONTRIBUTING.md](CONTRIBUTING.md).

---

If these images saved you a patching chore, a [star](https://github.com/meysam81/images) helps other
people find them.
