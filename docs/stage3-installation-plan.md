# Stage 3 — installation plan: host and cluster baseline

Updated: 2026-12-07. This document contains the Stage 3 host-preparation plan and execution record. User-approved host preparation sets A and B and K3s installation are complete. Contour/Envoy was installed afterward under separate approval; see [`docs/contour-installation-plan.md`](contour-installation-plan.md). NFS, Windows hosts, WSL global configuration, SAS images, and ESI deployment have not been changed or run.

## Decisions recorded

- **K3s release:** the initially proposed `v1.34.6+k3s1` (March 2026) was superseded before installation after verifying Kubernetes 1.34 is EOL. Installed release is `v1.36.7+k3s1`, within the general SAS LTS 2026.09 range of Kubernetes 1.34–1.36. The ESI-specific guide v_076 does not state a Kubernetes range. [K3s v1.36 release notes](https://docs.k3s.io/release-notes/v1.36.X), [Kubernetes 1.36 status](https://kubernetes.io/releases/1.36/)
- **Node name:** `espone`.
- **ESI hostname:** ESI v_076 asks for an FQDN. Proposed local test name is `espone.test`; it is a proposal, not a confirmed DNS name. The TLS certificate must include this exact name in its SAN. A Windows hosts mapping is not created by this project and should only be considered after the WSL ingress endpoint is validated. WSL NAT addresses can change.
- **Ingress:** Contour. Candidate release `1.33.7` is listed as tested with Kubernetes 1.34. Recheck the Contour compatibility matrix and SAS minimum immediately before installation. Disable K3s Traefik and retain K3s ServiceLB for the Envoy LoadBalancer service. [Contour compatibility matrix](https://projectcontour.io/resources/compatibility-matrix/), [K3s packaged components](https://docs.k3s.io/installation/packaged-components), [K3s networking](https://docs.k3s.io/networking/networking-services)
- **Storage:** K3s `local-path` is the RWO candidate. The in-distro NFSv4.0 server/export is host-tested and NFS CSI v4.13.6 is installed and healthy. A test StorageClass/PVC is Bound and two pods passed simultaneous shared-file checks. SAS claim compatibility and workload permissions remain a gate before ESI.

## Current issue disposition

| Finding | Proposed disposition | Status/evidence |
|---|---|---|
| IPv4 forwarding | Set to `1` and persist in `/etc/sysctl.d/90-k3s.conf`; validate actual CNI traffic after K3s installation. | Applied and verified after user approval; pod routing remains untested. |
| 2 GiB active swap | Do not disable it preemptively. K3s uses a packaged kubelet configuration and K3s examples show `failSwapOn=false`/`NoSwap`; confirm the actual generated config and kubelet startup logs after K3s is installed. Kubernetes upstream's standalone kubelet default is different, so upstream default alone is not enough. | Swap is active and unused in the recorded snapshot. K3s behavior is not yet verified in this target. |
| Docker Engine | Docker CE 29.10.1 installed from Docker's official Oracle Linux repository; service enabled and active. Use `sudo docker` for ESI operations that need the daemon. | Installed and daemon verified after user approval. [Docker Engine on Oracle Linux](https://docs.docker.com/engine/install/oraclelinux/)
| `kubectl` absent | K3s provides a `kubectl` subcommand/binary after K3s installation; validate whether the ESI environment can invoke it as required. Avoid a separate package unless needed. | Not present before K3s. ESI v_076 requires the command.
| `yq` absent | Select and verify a pinned upstream yq release and checksum, then install only after approval. Do not confuse Mike Farah's `yq` with other programs of the same name. | Missing from preflight; exact binary/version not yet selected.
| SAS Mirror Manager absent | Obtain the version and download instructions from SAS for order `0BZQNW` using the user's authorized SAS account. No source URL or credentials are guessed here. | `mirrormgr` missing from preflight; acquisition path/version remains unverified.
| `espone` versus ESI FQDN | Keep node name `espone`; use proposed `espone.test` as ESI FQDN only after confirming the supplied guide's field and the intended client path. | User chose `espone`; `espone.test` is a proposal to meet the FQDN requirement.

## Prepared K3s configuration example

[`config/k3s/config.yaml.example`](../config/k3s/config.yaml.example) is a repository-only draft for later review. It pins the node name and disables Traefik. It deliberately omits options that require target validation. K3s configuration options are documented upstream. This file is not installed into `/etc/rancher/k3s/` and does not install K3s.

## Approved command sets A and B

These are the command sets originally proposed for approval. The user approved and ran them on 2026-12-07; exact executed commands and any corrective steps are recorded below.

### A. Enable and persist IPv4 forwarding

```bash
sudo sh -c 'test ! -e /etc/sysctl.d/90-k3s.conf || exit 1; printf "%s\n" "net.ipv4.ip_forward = 1" > /etc/sysctl.d/90-k3s.conf; sysctl -w net.ipv4.ip_forward=1'
sysctl net.ipv4.ip_forward
```

Purpose: make host IPv4 forwarding persist across distro starts for pod/service routing. Expected change: creates `/etc/sysctl.d/90-k3s.conf` only if that path does not already exist, then applies this one sysctl. Risk: host routing behavior changes. Rollback: remove only the file created for this task, run `sudo sysctl -w net.ipv4.ip_forward=0`, and verify. The command exits without changing anything if the file already exists.

### B. Install Docker Engine from the official Docker Oracle Linux repository

```bash
sudo dnf -y install dnf-plugins-core
sudo dnf config-manager --add-repo https://download.docker.com/linux/oracle/docker-ce.repo
sudo dnf -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker
docker version
```

Purpose: satisfy the Docker Engine dependency documented by ESI v_076. Expected changes: installs Docker CE packages and dependencies, adds Docker's DNF repository, enables and starts `docker.service`; K3s will still use its own containerd. Risks: package/repository changes, storage use, daemon privileges, and Docker/K3s networking or firewall interaction. Rollback: `sudo systemctl disable --now docker`, then `sudo dnf remove docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin`; remove `/etc/yum.repos.d/docker-ce.repo` only if this task created it and it remains unchanged. Do not remove Docker images, containers, or volumes. Review DNF's proposed transaction; package removal may leave dependencies installed. First inspect installed/conflicting packages and repository state; do not run Docker's uninstall-conflict command automatically.

### Deferred until the relevant stage

- K3s was installed under separate user approval. The exact command, SELinux warning handling and validation are recorded in `docs/k3s-installation.md`.
- Contour/Envoy installation and the temporary test route are complete; WSL/Windows route reachability passed. NFS CSI deployment and NFS export/service configuration are complete. Generic RWX PVC testing passed; SAS claim/permission validation and Windows hosts mapping remain for their own stage review.
- Do not disable swap unless the actual K3s kubelet configuration/logs show that it is required. If it is required, submit a separate reversible plan after checking how WSL provisions the swap file.
- Do not install `yq` until its upstream source, pinned version and checksum are recorded. Obtain SAS Mirror Manager using SAS's matching instructions.

## Approval checklist

The user approved and completed command sets A (IPv4 forwarding) and B (Docker Engine). Read-only checks for existing Docker/Podman/containerd packages and Docker repository configuration were run first. This approval does not authorize K3s, Contour, NFS, Windows hosts changes, image downloads, or ESI execution.

## Execution record — 2026-12-07

The user approved A and B. Read-only prechecks confirmed Oracle Linux Server 9.5, no `/etc/sysctl.d/90-k3s.conf`, no `/etc/yum.repos.d/docker-ce.repo`, no Docker/Podman/containerd/runc RPMs, and no Docker DNF repository. The approved command sequence was attempted, but `sudo` required a password and reported `sudo: a password is required` in the execution session. Because no credential was provided to the process, command A did not create its file or change `net.ipv4.ip_forward` (still `0`), and the `&&` sequence stopped before any Docker installation step. A subsequent read-only check confirmed no Docker repository or related packages were added. Docker service state could not be queried from the restricted inspection context (`systemctl` bus access denied). No OS changes were made. To complete the already-approved work, the commands must be run in an interactive Oracle Linux terminal where sudo authentication can be supplied locally; do not send a password in chat.

## Sudo recheck — 2026-12-07

After the user added `alexbashiot` to `wheel`, an out-of-sandbox check confirmed the effective groups include `wheel`, but `sudo -n id -u` still returned `sudo: a password is required`; `sudo -n -l` returned the same. Therefore no privileged command was retried. Wheel membership alone does not establish a `NOPASSWD` rule. No sudoers or other OS configuration was changed.

The user later reported adding a `NOPASSWD` rule. A fresh out-of-sandbox `sudo -n id -u` check still returned `sudo: a password is required`; A and B were not run again, and no system state was changed.

## Approved execution — 2026-12-07

The user confirmed passwordless sudo and asked to retry A and B. `sudo -n id -u` returned `0`. Prechecks again found no existing K3s sysctl file, Docker repository, or conflicting container runtime packages.

- **A:** `net.ipv4.ip_forward` is now `1`. The first approved command revealed `/etc/sysctl.d` did not exist: the runtime sysctl write succeeded, but the file write failed. To complete the already-approved persistent setting, created `/etc/sysctl.d` with mode `0755`, wrote `/etc/sysctl.d/90-k3s.conf` with `net.ipv4.ip_forward = 1`, re-applied the sysctl, and verified both file content and runtime value.
- **B:** Docker CE was installed from Docker's Oracle Linux repository and `docker.service` is enabled and active. Installed versions: Docker Engine/CLI `29.10.1`, Docker Compose plugin `5.8.1`, Buildx `0.39.1`, Docker `containerd.io` `2.4.2`, and runc `1.5.3`. Dependencies included `container-selinux`, `nftables`, and `jansson`; the preexisting `dnf-plugins-core` and related packages were upgraded. The repository GPG key fingerprint matched the fingerprint published in Docker's Oracle Linux installation instructions.
- `sudo docker version` successfully queried both client and server. Plain `docker version` as `alexbashiot` cannot access `/var/run/docker.sock`; the account is not in the `docker` group. The user accepts using sudo for operations that need root and does not require Docker group membership.
- Docker startup logs reported attempts to delete nonexistent `docker-bridges` nftables tables, then completed initialization and began listening on `/run/docker.sock`; the service is active. Validate Docker/K3s networking after K3s installation.
- At the end of the A/B execution, no K3s, Contour, NFS, SAS image, or ESI workflow had been installed or run. K3s was installed later under separate approval; see [`docs/k3s-installation.md`](k3s-installation.md).

### Commands executed

Passwordless sudo check:

```bash
sudo -n id -u
```

It returned `0`. The pre-install checks confirmed the sysctl file and Docker repo did not exist, found no conflicting Docker/Podman/containerd/runc RPMs, and found no Docker repo configured.

The approved command sequence was run (all privileged commands used `sudo -n`):

```bash
sudo -n sh -c 'test ! -e /etc/sysctl.d/90-k3s.conf || exit 1; printf "%s\n" "net.ipv4.ip_forward = 1" > /etc/sysctl.d/90-k3s.conf; sysctl -w net.ipv4.ip_forward=1'
sysctl net.ipv4.ip_forward
sudo -n dnf -y install dnf-plugins-core
sudo -n dnf config-manager --add-repo https://download.docker.com/linux/oracle/docker-ce.repo
sudo -n dnf -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo -n systemctl enable --now docker
docker version
```

The first shell command exposed that `/etc/sysctl.d` itself was absent. Its redirection failed, but the subsequent `sysctl -w` still ran because the command used semicolons; the overall command therefore returned success and set the runtime value to `1` without persisting it. The directory and file were then created with this corrective command and both the file and runtime value were verified:

```bash
sudo -n install -d -m 0755 /etc/sysctl.d
sudo -n sh -c 'test ! -e /etc/sysctl.d/90-k3s.conf || exit 1; printf "%s\n" "net.ipv4.ip_forward = 1" > /etc/sysctl.d/90-k3s.conf'
sudo -n sysctl -w net.ipv4.ip_forward=1
cat /etc/sysctl.d/90-k3s.conf
sysctl net.ipv4.ip_forward
```

The unprivileged `docker version` command at the end of the approved sequence failed with permission denied on the Docker socket. These checks verified the service and root-mediated daemon access:

```bash
sudo -n systemctl is-enabled docker
sudo -n systemctl is-active docker
sudo -n systemctl --no-pager --full status docker
sudo -n docker version
```

## References

- [K3s v1.34 release notes](https://docs.k3s.io/release-notes/v1.34.X)
- [K3s requirements](https://docs.k3s.io/installation/requirements)
- [K3s configuration](https://docs.k3s.io/installation/configuration)
- [Kubernetes swap management](https://v1-34.docs.kubernetes.io/docs/concepts/cluster-administration/swap-memory-management/)
- [Docker Engine installation on Oracle Linux](https://docs.docker.com/engine/install/oraclelinux/)
- [SAS LTS 2026.09 platform notes](https://documentation.sas.com/api/collections/itopscdc/v_047/docsets/itopswn/content/itopswn.pdf?locale=en)
