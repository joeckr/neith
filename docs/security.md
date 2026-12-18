# Security & Hardened Architecture

Standard `openresty` images run as `root` by default, ship shells and package managers, do not bundle OpenID Connect (OIDC) Lua modules in minimal variants, and require permission adjustments to run under non-root UIDs in restricted Kubernetes clusters and rootless Podman environments.

---

## Shell-less Multi-Stage Docker Hardened Images (DHI) Architecture

The [`Dockerfile`](../Dockerfile) produces a minimal, shell-less hardened image built on Docker Hardened Images (`dhi.io/openresty:1-debian13`):

- **Minimal Shell-less Runtime (Multi-Stage Build)**: Installs `lua-resty-openidc` (and dependencies `lua-resty-http`, `lua-resty-session`, `lua-resty-jwt`) via `luarocks` in `dhi.io/openresty:1-debian13-dev`, then copies only `/usr/share/openresty/luajit/lib/lua/5.1` and `/usr/share/openresty/luajit/share/lua/5.1` into the shell-less `dhi.io/openresty:1-debian13` runtime image without shipping compilers, `luarocks`, `curl`, `bash`, or a package manager.
- **Non-Root User (`USER 65532`)**: The container executes as the DHI `nonroot` user (`USER 65532`) so it never runs as UID `0` and avoids Nginx's root `chown()` behavior on temp directories.
- **No Shell Entrypoint / Native DNS Resolution**: OpenResty starts directly via `ENTRYPOINT ["/opt/openresty/bin/openresty"]` with static read-only configs (`0644`) copied into `/opt/openresty/nginx/conf/nginx.conf`, `/etc/nginx/conf.d/`, and `/etc/nginx/oidc/`. `src/oidc.conf` uses OpenResty's native `resolver local=on valid=30s;` instead of shell-based `envsubst` templating.
- **Unprivileged Ports & Ephemeral Temp Paths**: OpenResty listens on unprivileged ports `8080` (gateway) and `8000` (`/healthz`), writes its PID file to `/tmp/nginx.pid`, stores all `*_temp_path` buffers directly under `/tmp/{client,proxy,fastcgi,uwsgi,scgi}` (so Nginx creates them automatically even when `/tmp` is replaced by a fresh Kubernetes `emptyDir`), and logs to `/dev/stdout` and `/dev/stderr`, allowing all Linux capabilities (`ALL`) to be dropped.

---

## Kubernetes PSS `restricted` Standards & Compliance Matrix

The Helm chart in [`deploy/helm/`](../deploy/helm/) enforces hardened pod defaults:

- **Non-Root Execution**: `podSecurityContext.runAsNonRoot: true`, `fsGroup: 65532`, paired with `USER 65532` in the container image.
- **Drop All Capabilities**: `securityContext.capabilities.drop: ["ALL"]`.
- **No Privilege Escalation**: `securityContext.allowPrivilegeEscalation: false`.
- **RuntimeDefault Seccomp**: `podSecurityContext.seccompProfile.type: RuntimeDefault`.
- **Credential Protection**: `automountServiceAccountToken: false` on the pod spec.
- **Read-Only Root Filesystem (`KSV-0014`)**: `securityContext.readOnlyRootFilesystem` is set to `true`. All configs are read-only (`0644`) in `/opt/openresty/nginx/conf/` and `/etc/nginx/`, and the Helm chart mounts an `emptyDir` volume at `/tmp`.

### Compliance Matrix

| Security Dimension | Restricted Standard Requirement | Implementation in This Repo |
|---|---|---|
| **Base Image** | Minimal, hardened, shell-less runtime | `dhi.io/openresty:1-debian13` (built from `dhi.io/openresty:1-debian13-dev`) |
| **Build Execution** | Unprivileged / rootless builder compatible | Multi-stage build runs cleanly via rootless Podman/Buildah (`mise run build` / `mise run compose`) after `docker login dhi.io` / `podman login dhi.io` |
| **User ID** | Non-root UID (`runAsNonRoot: true`) | `USER 65532` in `Dockerfile` + `runAsNonRoot: true` and `fsGroup: 65532` in `deploy/helm/values.yaml` |
| **Runtime Attack Surface** | No shell or package manager in final image | Direct `ENTRYPOINT ["/opt/openresty/bin/openresty"]`; no `sh`/`bash`/`apt`/`luarocks` in runtime stage |
| **Capabilities** | Must drop `ALL` capabilities | `capabilities.drop: ["ALL"]` in `deploy/helm/` |
| **Privilege Escalation** | Prohibited (`allowPrivilegeEscalation: false`) | Configured in Helm `securityContext` |
| **Seccomp Profile** | `RuntimeDefault` or `Localhost` | `seccompProfile: { type: RuntimeDefault }` |
| **Service Account Token** | Disabled unless required | `automountServiceAccountToken: false` in pod spec |
| **Port Binding** | Unprivileged (`> 1024`) | Listens on ports `8080` (gateway) and `8000` (`/healthz`) (`EXPOSE 8080 8000`) |
| **Root Filesystem** | Read-only (`KSV-0014`) | `readOnlyRootFilesystem: true` with an `emptyDir` mount on `/tmp` |

---

## Local Environment & Hardened Podman Setup

To ensure containerized applications and Helm charts tested locally run cleanly when deployed to hardened Kubernetes environments, this repository is designed to be used alongside the Podman configuration in [joeckr/dotfiles](https://github.com/joeckr/dotfiles).

The dotfiles repository provides a centralized [`containers.conf`](https://github.com/joeckr/dotfiles/blob/main/containers/containers.conf) (deployed to `~/.config/containers/containers.conf`) that configures Podman to enforce rootless and hardened container runtime restrictions in testing:

| Security Rule | Podman Configuration | Description |
|---|---|---|
| **Random UID (`MustRunAsRange`)** | `userns = "auto"` | Allocates dynamic subordinate UID/GID ranges from `/etc/subuid` and `/etc/subgid`. Containers run unprivileged without mapping host root. |
| **Drop Capabilities** | `default_capabilities = ["NET_BIND_SERVICE"]` | Drops standard root capabilities (`CHOWN`, `DAC_OVERRIDE`, `FOWNER`, `SETUID`, `SETGID`, `SYS_CHROOT`, etc.) and permits only `NET_BIND_SERVICE`. |
| **Disallow Privileged** | `privileged = false` | Disallows privileged container execution by default. |
| **Seccomp Profile** | `seccomp_profile = "/usr/share/containers/seccomp.json"` | Enforces the runtime default seccomp profile (`RuntimeDefault`). |
| **Namespace Isolation** | `cgroupns`, `ipcns`, `pidns`, `utsns = "private"` | Enforces private container namespaces (host namespaces are forbidden in restricted profiles). |

### macOS Podman Machine Integration

On macOS, the dotfiles installer script (`brew/podman.sh`) automates the machine lifecycle:

1. Deploys `containers/containers.conf` to `~/.config/containers/containers.conf` on the host.
2. Initializing `podman machine init` automatically mounts `~/.config/containers` into `/etc/containers` inside the Fedora CoreOS VM.
3. Automatically symlinks `/etc/containers/containers.conf` to the VM user's config (`~core/.config/containers/containers.conf`) and restarts the Podman API service so all container executions immediately enforce these constraints.
