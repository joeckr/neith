# Neith

A hardened, rootless **OpenResty OIDC App Gateway** container image (`ghcr.io/joeckr/neith`) built on Docker Hardened Images (`dhi.io/openresty:1-debian13`) with `lua-resty-openidc`, paired with a reference Helm chart (`deploy/helm/`) compliant with rootless container standards and Kubernetes Pod Security Standards (`restricted`).

---

## Features

- **Dual OIDC Authentication Modes**:
  - **Web App Flow**: Browser requests authenticate via OIDC Authorization Code flow (`resty.openidc.authenticate`) backed by an Nginx shared-memory session store (`lua_shared_dict sessions 10m`).
  - **API Bearer Token Validation**: Requests carrying `Authorization: Bearer <token>` or `Accept: application/json` validate tokens locally via JWKS (`resty.openidc.bearer_jwt_verify`, default) or via OAuth 2.0 token introspection (`OIDC_BEARER_VALIDATION_METHOD=introspect`), exporting validated tokens to `$backend_auth_token`.
  - **CORS Preflight, RP-Initiated Logout & Health Probes**: `OPTIONS` requests pass through with `200 OK`, `/logout` / `/logged_out/` endpoints are built in (`src/logout.conf`), and an unauthenticated `/healthz` endpoint listens on port `8000` (`src/healthz.conf`).
- **Shell-less Multi-Stage Docker Hardened Image (DHI)**:
  - Installs `lua-resty-openidc` (`lua-resty-http`, `lua-resty-session`, `lua-resty-jwt`) in `dhi.io/openresty:1-debian13-dev` and copies only the LuaJIT runtime libraries into the shell-less `dhi.io/openresty:1-debian13` runtime image.
  - Executes directly via `/opt/openresty/bin/openresty` as `USER 65532`, listens on ports `8080` (gateway) and `8000` (`/healthz`), uses native OpenResty `resolver local=on` DNS resolution (no shell entrypoint or `envsubst`), and includes modular `/etc/nginx/oidc/*.conf` routing.
- **Reference Helm Chart (`deploy/helm/`)**:
  - Deploys `neith` with Kubernetes PSS `restricted` defaults (`runAsNonRoot: true`, `fsGroup: 65532`, `readOnlyRootFilesystem: true`, `capabilities.drop: ["ALL"]`, `seccompProfile: RuntimeDefault`, `automountServiceAccountToken: false`), `/healthz` probes on port `8000`, and flexible `existingSecret` / chart-managed secret wiring.
- **Structured Documentation (`docs/`)**:
  - Dedicated guides for Helm chart consumption, hardened security architecture, and 3-tier validation.
- **Environment & Tooling (`mise` & `hk`)**:
  - `mise.toml`: Pinned tool versions (`helm`, `trivy`, `hadolint`, `shellcheck`, `betterleaks`, `addlicense`, `actionlint`, `zizmor`, `hk`, `pkl`, `tombi`, `yamllint`) and task aliases.
  - `hk.pkl`: Git hooks and checks enforcing Conventional Commits, branch protection, secret scanning, Dockerfile/shell/Helm linting, Trivy IaC config scanning, and workflow security audits.
- **GitHub Actions CI (`.github/workflows/`)**:
  - Reusable workflows powered by [`joeckr/ci-templates`](https://github.com/joeckr/ci-templates) (`v1.26.0`, with `dhi-login: true` for `dhi.io` builds):
    - `lint.yml`: `actionlint`, `commitlint`, `hadolint`, and `shellcheck`.
    - `security.yml`: `betterleaks`, `sbom`, `trivy-fs`, `trivy-config` (`deploy/`), and `zizmor`.
    - `trivy-image.yml`: Scheduled weekly CVE scan of `ghcr.io/joeckr/neith:latest`.
    - `release.yml` & `test_release.yml`: Automated Semantic Versioning (including Dependabot bumps), `deploy/helm/Chart.yaml` version syncing, multi-arch OCI image builds/attestations (requiring `DHI_USERNAME` and `DHI_TOKEN` repository secrets for `dhi.io`), Helm chart dry-run validation, and PR dry-run checks.
    - `cleanup-ghcr.yml`: Scheduled weekly GHCR untagged package cleanup.

---

## Documentation

Extended guides live under [`docs/`](docs/README.md):

- [Reference Helm Chart & Configuration](docs/chart.md) — Consuming the image and Helm chart from `lab-*` repos, OIDC & Bearer token environment variables, `existingSecret` wiring, and chart values.
- [Security & Hardened Architecture](docs/security.md) — Multi-stage shell-less DHI Dockerfile design, `USER 65532`, PSS `restricted` compliance matrix, and hardened Podman setup.
- [Testing & Validation](docs/testing.md) — 3-tier validation across Compose (`compose.yml`/`compose.upstream.yml`), `podman play kube`, live Kubernetes `helm install`, and Trivy scanning.

---

## Directory Structure

```text
.
├── .github/
│   ├── dependabot.yml
│   ├── FUNDING.yml
│   └── workflows/
│       ├── cleanup-ghcr.yml         # Weekly GHCR untagged image cleanup
│       ├── lint.yml                 # actionlint, commitlint, hadolint, shellcheck
│       ├── release.yml              # Semantic release, multi-arch OCI build, and Helm dry-run
│       ├── security.yml             # betterleaks, sbom, trivy-fs, trivy-config, zizmor
│       ├── test_release.yml         # PR dry-run for release, Helm packaging, and OCI build
│       └── trivy-image.yml          # Weekly CVE scan of published image
├── deploy/
│   └── helm/
│       ├── Chart.yaml               # Helm chart definition (neith)
│       ├── values.yaml              # Default configuration values (PSS restricted)
│       ├── .helmignore              # Ignore rules for chart packaging
│       └── templates/               # Kubernetes manifests (Deployment, Service, Secret)
├── docs/
│   ├── README.md                    # Documentation index
│   ├── chart.md                     # Chart usage, OIDC env vars, and secret wiring
│   ├── security.md                  # Rootless architecture, PSS compliance, and Podman setup
│   └── testing.md                   # 3-tier validation and Trivy scanning guide
├── src/
│   ├── client.conf                  # Default static location block (/) serving /usr/share/nginx/html
│   ├── healthz.conf                 # Port 8000 /healthz liveness/readiness server block
│   ├── index.html                   # Default landing page (/usr/share/nginx/html/index.html)
│   ├── logout.conf                  # OIDC /logout and /logged_out/ location blocks
│   ├── nginx.conf                   # Core OpenResty config (/opt/openresty) with /tmp/* temp paths
│   └── oidc.conf                    # Port 8080 server block with native resolver & Lua OIDC/Bearer auth
├── Dockerfile                       # Multi-stage dhi.io/openresty:1-debian13 shell-less OIDC gateway
├── compose.yml                      # Local Compose stack building and running Neith
├── compose.upstream.yml             # Baseline Compose stack using upstream dhi.io/openresty:1-debian13
├── hk.pkl                           # hk git hooks and checks configuration
├── mise.toml                        # Mise tools and tasks
└── README.md
```

---

## Quick Start & Tasks

### Setup

```bash
# Install tools, git hooks, and repository settings
mise run install

# Authenticate to Docker Hardened Images (required before local builds)
docker login dhi.io
# or with Podman:
podman login dhi.io
```

> **CI Secrets**: GitHub Actions workflows (`release.yml` and `test_release.yml`) authenticate to `dhi.io` using the `DHI_USERNAME` and `DHI_TOKEN` repository secrets.

### Available Tasks

Run tasks with `mise run <task>`:

| Task | Description | Command |
|---|---|---|
| `install` | Install tools, set up git hooks, and apply GitHub repo settings | `hk install --mise` (depends on `repo-settings`) |
| `repo-settings` | Enable delete-branch-on-merge, security alerts, and branch ruleset via `gh` | `gh repo edit ...` |
| `hk` (or `check`) | Run all linters and hook checks | `hk check --all` |
| `build` | Build local test container image for `linux/amd64` | `podman buildx build --platform linux/amd64 -t ghcr.io/joeckr/neith:test . --load` |
| `compose` | Build and start local container stack with Podman Compose | `podman compose up -d --build` |
| `down` | Stop local Podman Compose stack | `podman compose down` |
| `logs` | View Podman Compose logs | `podman compose logs -f` |
| `play` | Render chart and test manifests locally with Podman Play Kube | `podman play kube rendered.yaml --publish-all` |
| `play-d` | Stop and remove Podman Play Kube pods | `podman play kube rendered.yaml --down` |
| `helm-d` | Build Helm chart dependencies | `helm dependency build deploy/helm/` |
| `helm-l` | Lint Helm chart | `helm lint deploy/helm/` |
| `helm-t` | Render Helm chart templates to `rendered.yaml` | `helm template test deploy/helm/ > rendered.yaml` |
| `helm-i` | Install Helm chart to current Kubernetes cluster | `helm install test deploy/helm/` |
| `helm-u` | Uninstall Helm chart release from cluster | `helm uninstall test` |
| `trivy-config` | Scan `deploy/` for IaC misconfigurations | `trivy config --severity CRITICAL,HIGH --exit-code 1 deploy` |
| `trivy-fs` | Scan repository filesystem for security vulnerabilities | `trivy fs .` |
| `trivy-i` | Build and scan the container image with Trivy | `trivy image ghcr.io/joeckr/neith:test` |

---

## Conventional Commits & Releases

Commits must follow the [Conventional Commits](https://www.conventionalcommits.org/) specification:

- `feat: add new feature` -> Triggers a **minor** release (e.g., `v0.1.0` -> `v0.2.0`).
- `fix: resolve issue` -> Triggers a **patch** release (e.g., `v0.1.0` -> `v0.1.1`).
- `feat!: breaking change` -> Triggers a **major** release.
- `chore:`, `docs:`, `ci:`, `test:`, `refactor:` -> Maintenance changes (no release bump).

Upon merging to `main`, the `release.yml` workflow automatically computes the next version, updates `version` and `appVersion` in `deploy/helm/Chart.yaml`, creates a Git tag, publishes a GitHub Release, validates Helm chart packaging (`dry-run: true`), and builds and pushes the signed multi-arch `ghcr.io/joeckr/neith` OCI image.

## Support

If you find this project useful, consider supporting my work on [Ko-fi](https://ko-fi.com/joeckr):

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/joeckr)

## License

Licensed under the Apache License, Version 2.0. Please refer to the [LICENSE](LICENSE) file for details. This license applies to the repository files (Dockerfiles, scripts, configurations, and Helm charts); upstream software packaged inside the container image retains its respective license (documented in the published SBOM).
