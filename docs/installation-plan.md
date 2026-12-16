# Installation plan

Status: Host, K3s, Contour, NFS/CSI, basic RWO/RWX storage tests, ESI configuration initialization, and workload image transfer/import are complete. All nine workload image references are present in K3s containerd namespace `k8s.io`. Final ESI deployment preflight and `workflow run` remain. Target: SAS ESP LTS 2026.09.

## Stage 0 — Resolve release and sizing

1. Target ESP LTS release is 2026.09, as specified by the user. Use ESI image/build selected with SAS Mirror Manager and the supplied v_076 guide.
2. The user has decided to treat Oracle Linux Server 9.5 as supported for this project. This is the project's accepted premise and is no longer an installation blocker.
3. Use a separate Docker Engine for ESI v_076; K3s keeps its bundled containerd. cri-dockerd remains an alternative only.
4. The v_076 guide states its work-environment assumptions as RHEL 8 and lists required commands: `base64`, `curl`, `cut`, `docker`, `grep`, `jq`, `kubectl`, `sha256sum`, `unzip`, `yq`; it also requires SAS Mirror Manager. This project retains the user's OL 9.5 WSL2 premise; it is not represented as a guide-certified platform.
5. The guide requires existing RWO storage for PostgreSQL, RWX storage for ESP project storage, and user-provisioned Contour (selected by the user) with a user-provided TLS certificate secret. It gives no PVC capacities in the own-cluster procedure. Plan to disable K3s bundled Traefik.
6. SAS LTS 2026.09 platform requirements specify Kubernetes 1.34.x–1.36.x and Contour 1.33.0 or later. The previously proposed K3s `v1.34.6+k3s1` was superseded because Kubernetes 1.34 reached end of life. Installed pin: `v1.36.7+k3s1`, an active supported Kubernetes minor within SAS's general range; exact ESI-specific support is not separately stated in v_076. [SAS LTS 2026.09 What's New](https://documentation.sas.com/api/collections/itopscdc/v_047/docsets/itopswn/content/itopswn.pdf?locale=en), [Kubernetes 1.36 release status](https://kubernetes.io/releases/1.36/), [K3s v1.36 release notes](https://docs.k3s.io/release-notes/v1.36.X)
7. The latest target preflight reports 62 GiB free on Windows C: (earlier snapshot: 71 GiB). Confirm image sizes and WSL VHD limits before mirroring.

**Gate:** do not alter the OS or install components without a separate explicit approval for exact commands.

## Stage 1 — Target-context validation (read-only)

The user-provided output from the normal distro confirms PID 1/systemd, cgroup v2, network interfaces/routes, iptables-nft, kernel config, and active-but-idle swap. The refreshed preflight shows that `system.slice` exposes memory and pids but not the CPU controller. This is expected until a CPU resource-control property activates that controller; `CPUAccounting=yes` alone does not do so on cgroup v2. K3s documents cgroups generally as a startup requirement, so this finding alone does not block K3s installation. CPU resource enforcement must be enabled and validated before relying on pod CPU requests/limits. No registry connectivity test is included.

The user accepts the cgroup CPU finding as satisfied for proceeding with K3s installation/start. CPU enforcement for workload requests/limits remains a later validation item.

**Gate:** all checks must pass or be documented as accepted lab limitations.

## Stage 2 — Prepare prerequisites (preparation approved; system mutations not approved)

1. `scripts/stage2-preflight.sh` is a read-only check for systemd, swap, cgroup controllers, sysctls, resources and tool availability. Run it as the configured regular user in the target distro.
2. The direct Stage 2 target run confirmed `base64`, `curl`, `cut`, `grep`, `jq`, `sha256sum`, and `unzip`; at that time `yq`, Docker, kubectl, and SAS Mirror Manager (`mirrormgr`) were missing. Docker, `yq`, K3s-provided kubectl, and `mirrormgr` have since been prepared. `yq` v4.54.3 is installed project-locally under Git-ignored `config/mirrormgr/bin/` after checksum verification.
3. ESI v_076 confirms Docker, `yq`, kubectl and SAS Mirror Manager as requirements. Docker is installed from Docker's Oracle Linux repository; Mike Farah `yq` v4.54.3 is installed project-locally after checksum verification; SAS Mirror Manager v0.41.0 is present under the ignored project directory. K3s provides kubectl. These tool prerequisites are prepared.
4. The Stage 2 snapshot showed `net.ipv4.ip_forward=0` and 2 GiB active-but-idle swap. IPv4 forwarding is now persistently enabled. Do not change swap preemptively: inspect the actual K3s-generated kubelet configuration and startup logs after installation; K3s packages its own kubelet defaults.
5. After K3s installation, use a supported systemd CPU resource property on `k3s.service` and verify the service's delegated cgroup exposes CPU controls before validating workloads that request CPU limits.
6. The current OS preparation approval covers repository files and read-only/dry-run work only. Package installation or system configuration requires a fresh approval with exact commands, effects, risks and rollback.

**Gate:** submit exact commands, expected changes, risks and rollback for any OS mutation before execution. No such mutation command is authorized yet.

## Stage 3 — Docker host tool (required by ESI v_076)

1. **Complete:** Docker CE 29.10.1, CLI, Compose 5.8.1 and Buildx 0.39.1 are installed from Docker's Oracle Linux repository; `docker.service` is enabled and active. `sudo docker version` verified the daemon.
2. Validate daemon startup, image command behavior, cgroup/runtime interaction with K3s, and service persistence. Do not restart WSL without separate approval.
3. Keep K3s Kubernetes workloads on K3s containerd unless the official guide directs otherwise. The Docker daemon socket currently requires `sudo`; the user accepts privileged administration and does not request Docker group membership.

**Gate:** no SAS images and no ESI workflows at this stage.

## Stage 4 — K3s cluster and ingress planning

1. **K3s installed:** `v1.36.7+k3s1`, node name `espone`, bundled containerd. See [`docs/k3s-installation.md`](k3s-installation.md) for exact commands, SELinux installer handling and validation results. The earlier v1.34 pin was superseded after confirming that branch was end of life.
2. Contour v1.33.8 and Envoy v1.38.9 are installed under separate user approval. The Kustomize overlay sets Envoy Service to ClusterIP and preserves Envoy hostPorts 80/443 to avoid conflict with K3s ServiceLB. The approved temporary HTTPProxy test is valid and reachable from WSL and Windows; SAS hostname TLS remains untested. See [Contour installation and validation plan](contour-installation-plan.md) and [route-test record](contour-route-test-plan.md). [Contour v1.33.8 release](https://github.com/projectcontour/contour/releases/tag/v1.33.8), [SAS LTS 2026.09 requirements](https://documentation.sas.com/api/collections/sasadmincdc/v_060/docsets/itopswn/content/itopswn.pdf?locale=en), [K3s networking](https://docs.k3s.io/networking/networking-services)
3. Node readiness and the temporary route have been validated; SAS FQDN/TLS and workload networking remain to validate during storage/ESI stages.
4. Keep a backup of generated configuration and document recovery.

**Gate:** cluster validation must pass before storage setup.

## Stage 5 — Storage validation

1. ESI v_076 requires an existing RWO StorageClass for PostgreSQL and an RWX StorageClass for ESP project storage. The own-cluster guide does not state PVC capacities.
2. **RWO smoke test passed:** PVC `local-path-rwo-test` bound to `local-path` and the test pod completed its mounted write/read. PV and PVC remain present; `local-path` has reclaim policy `Delete`. See `docs/nfs-csi-stage-plan.md` for commands and results.
3. Do not use two bare directories as RWO/RWX StorageClasses. The user-selected design is K3s local-path for RWO and an in-distro NFS server with NFS CSI dynamic provisioning for RWX. The NFSv4.0-only loopback host mount/write/read/unmount test passed on 2026-12-08. On 2026-12-14, the `rdma=n` startup warning was corrected by unsetting the base RDMA keys and removing RDMA from the task drop-in. NFS started cleanly; the selected all-squash UID/GID 1000 export was applied and the host mount/write/read test passed. Existing wildcard rpcbind port 111 is unchanged. This is risk reduction, not a kernel fix. NFS CSI v4.13.6 is installed and healthy. The test StorageClass/PVC provisioned and two pods passed cross-read validation; ESI claim compatibility and SAS workload permissions remain to be verified. See [NFS RWX plan](nfs-rwx-plan.md), [NFS CSI stage plan](nfs-csi-stage-plan.md), and [NFS preflight/test record](nfs-rwx-preflight.md). [NFS CSI driver](https://github.com/kubernetes-csi/csi-driver-nfs)
4. The order's broader SAS Viya assets separately contain an ESP Studio PVC (RWX, 5Gi default); do not infer that this is the ESI claim or size.
5. **RWO/RWX basic tests complete:** RWO PVC binding and a pod mounted write/read passed; RWX PVC binding and two-pod cross-read passed. SAS claim/UID behavior, persistence across pod recreation, reclaim behavior, and workload permissions remain unverified.

**Gate:** basic RWO/RWX tests passed. Review SAS-specific claim and permission behavior against the generated ESI resources before and during deployment; do not treat the generic smoke tests as proof of SAS compatibility.

## Stage 6 — SAS Mirror Manager preparation

1. **ESI installer image complete:** the x64 installer was pulled/exported on the SAS-internal PC, transferred to the ignored project folder and loaded into Docker. ESI `configuration initialize` succeeded and generated the nine-image workload manifest. See [`docs/sas-mirror-manager-preparation.md`](sas-mirror-manager-preparation.md) and [`docs/esi-preparation.md`](esi-preparation.md).
2. The SAS-internal PC's Mirror Manager output identified the exact workload image tags. The nine image archives were acquired/exported on a SAS-connected PC, transferred into the ignored project folder, and source/target SHA-256 checksums were confirmed by the user. WSL still cannot resolve SAS entitlement endpoints. The manifest contains third-party images as well as SAS images.
3. During import on 2026-12-16, a read-only `df -h /var/lib/rancher` check showed 917 GiB available on the target Linux filesystem; image archives occupy roughly 7 GB.
4. **Completed 2026-12-16:** all nine images were imported into K3s containerd under `k8s.io`; exact references and `linux/amd64` platform were verified. Importing into Docker alone is insufficient.

**Gate:** workload image transfer/import is complete. `workflow run` remains a separate approval gate.

## Stage 7 — ESI configuration and deployment

1. Keep the initialized private ESI work directory and credentials restricted; use placeholders in repository examples.
2. `configuration initialize` populated `infrastructure.tlsMode: full-stack`; v_076 documents its Linkerd behavior under Microsoft Azure Only and omits the field from the BYOC sample. Leave the ESI-generated value unchanged; the guide does not establish that it deploys Linkerd in BYOC. Ask SAS to confirm only if a Linkerd decision is required.
3. Windows resolution for `espone.test` is now user-confirmed: the user added a hosts entry for `172.18.202.179`, and Windows `ping` resolved it and received replies. This confirms name resolution and ICMP only; validate HTTPS/Contour routing and certificate trust with `curl.exe -v https://espone.test/` after deployment and TLS Secret creation. The WSL resolver may still not resolve the Windows hosts entry.
4. The v_076-required Mike Farah `yq` CLI is present at `config/mirrormgr/bin/yq` (v4.54.3, Linux amd64); its SHA-256 was verified against the published release digest. No system package was installed.
5. Image tags are all versioned. Kubernetes defaults an omitted pull policy to `IfNotPresent`, which should use the imported images. Verify actual Pod policies and SAS-specific PVC/permissions after deployment.
6. Review final configuration and storage selections. Create the Contour TLS Secret with a certificate matching `espone.test` as a post-deployment task per SAS.
7. Run ESI `workflow run` only after a separate explicit approval.

Preparation and gate status are recorded in [`docs/esi-preparation.md`](esi-preparation.md). ESI `configuration initialize` succeeded and generated the nine-image manifest; the nine images are in K3s containerd. Basic RWO/RWX smoke tests passed, while SAS-specific claim permissions remain unverified. ESI `workflow run` has not been approved or run.

## Stage 8 — Post-deployment validation

Validate the operator, ESP services, companion applications, PVC binding/mounting, license status, event processing, logs and restart behavior. Document operational commands and recovery. Do not remove Kubernetes resources unless specifically approved.

## Approval checkpoints

- **Current:** ESI configuration initialization and workload image acquisition/transfer/import are complete. Final ESI preflight and `workflow run` remain separate approval gates.
- Later stages require separate approvals for OS/package/service changes, Docker, K3s, storage provisioners, SAS image downloads/imports and ESI deployment, in accordance with `AGENTS.md`.
