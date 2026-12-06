# Installation plan

Status: Stage 2 preparation only. User-approved target product: SAS Event Stream Processing LTS 2026.09. The supplied ESI guide v_076 has been reviewed from `docs/espex.pdf`. No OS changes, package installs, or service changes are approved by the Stage 2 preparation approval.

## Stage 0 — Resolve release and sizing

1. Target ESP LTS release is 2026.09, as specified by the user. Use ESI image/build selected with SAS Mirror Manager and the supplied v_076 guide.
2. The user has decided to treat Oracle Linux Server 9.5 as supported for this project. This is the project's accepted premise and is no longer an installation blocker.
3. Use a separate Docker Engine for ESI v_076; K3s keeps its bundled containerd. cri-dockerd remains an alternative only.
4. The v_076 guide states its work-environment assumptions as RHEL 8 and lists required commands: `base64`, `curl`, `cut`, `docker`, `grep`, `jq`, `kubectl`, `sha256sum`, `unzip`, `yq`; it also requires SAS Mirror Manager. This project retains the user's OL 9.5 WSL2 premise; it is not represented as a guide-certified platform.
5. The guide requires existing RWO storage for PostgreSQL, RWX storage for ESP project storage, and user-provisioned Contour (selected by the user) with a user-provided TLS certificate secret. It gives no PVC capacities in the own-cluster procedure. Plan to disable K3s bundled Traefik.
6. Confirm Windows free disk and WSL VHD limits. The provided discovery output reports 71 GiB free on the Windows C: mount, which is a capacity risk for image mirroring.

**Gate:** do not alter the OS or install components without a separate explicit approval for exact commands.

## Stage 1 — Target-context validation (read-only)

The user-provided output from the normal distro confirms PID 1/systemd, cgroup v2, network interfaces/routes, iptables-nft, kernel config, and active-but-idle swap. The refreshed preflight shows that `system.slice` exposes memory and pids but not the CPU controller. This is expected until a CPU resource-control property activates that controller; `CPUAccounting=yes` alone does not do so on cgroup v2. K3s documents cgroups generally as a startup requirement, so this finding alone does not block K3s installation. CPU resource enforcement must be enabled and validated before relying on pod CPU requests/limits. No registry connectivity test is included.

The user accepts the cgroup CPU finding as satisfied for proceeding with K3s installation/start. CPU enforcement for workload requests/limits remains a later validation item.

**Gate:** all checks must pass or be documented as accepted lab limitations.

## Stage 2 — Prepare prerequisites (preparation approved; system mutations not approved)

1. `scripts/stage2-preflight.sh` is a read-only check for systemd, swap, cgroup controllers, sysctls, resources and tool availability. Run it as the configured regular user in the target distro.
2. The user-provided inventory has `base64`, `curl`, `cut`, `grep`, `jq`, `sha256sum`, and `unzip`; `yq`, Docker and kubectl are missing. SAS Mirror Manager (`mirrormgr`) was not checked. Re-run the updated inventory to check it.
3. ESI v_076 confirms Docker, `yq`, kubectl and SAS Mirror Manager as requirements. Identify authoritative installation sources and versions before proposing package commands; do not infer package names or sources.
4. Current output shows `net.ipv4.ip_forward=0` and 2 GiB active-but-idle swap. Decide any sysctl/swap changes only from matching K3s/runtime documentation and a separate user approval.
5. After K3s installation, use a supported systemd CPU resource property on `k3s.service` and verify the service's delegated cgroup exposes CPU controls before validating workloads that request CPU limits.
6. The current OS preparation approval covers repository files and read-only/dry-run work only. Package installation or system configuration requires a fresh approval with exact commands, effects, risks and rollback.

**Gate:** submit exact commands, expected changes, risks and rollback for any OS mutation before execution. No such mutation command is authorized yet.

## Stage 3 — Docker host tool (required by ESI v_076)

1. Install Docker Engine for running the ESI container, as required by the supplied v_076 work-environment section.
2. Validate daemon startup, image command behavior, cgroup/runtime interaction with K3s, and service persistence. Do not restart WSL without separate approval.
3. Keep K3s Kubernetes workloads on K3s containerd unless the official guide directs otherwise.

**Gate:** no SAS images and no ESI workflows at this stage.

## Stage 4 — K3s cluster and ingress planning

1. Install a release-compatible K3s version with containerd, using official K3s documentation and version constraints from SAS.
2. The user selected Contour. Disable K3s's bundled Traefik at cluster installation, then deploy Contour/Envoy and provide its TLS certificate secret before ESI. K3s ServiceLB can serve Envoy's LoadBalancer service using host ports; verify WSL/Windows reachability. NodePort is a fallback if ServiceLB does not fit the tested network path.
3. Validate node readiness, DNS, CNI, service routing, pod scheduling and access from the intended client.
4. Keep a backup of generated configuration and document recovery.

**Gate:** cluster validation must pass before storage setup.

## Stage 5 — Storage validation

1. ESI v_076 requires an existing RWO StorageClass for PostgreSQL and an RWX StorageClass for ESP project storage. The own-cluster guide does not state PVC capacities.
2. Configure/test RWO storage, using K3s local-path if compatible with the generated ESI claim.
3. Do not use two bare directories as RWO/RWX StorageClasses. Use a directory-backed RWO local-path volume for PostgreSQL and an NFS-exported directory plus a compatible dynamic provisioner/StorageClass for RWX project storage. Validate the NFS server in WSL or choose an external server after approval. The order's broader SAS Viya assets separately contain an ESP Studio PVC (RWX, 5Gi default); do not infer that this is the ESI claim or size.
4. Verify read/write from separate pods, ownership, permissions, reclaim behavior and persistence across pod restart. Avoid deleting PVCs during validation.

**Gate:** all required access modes and permission semantics must pass before ESI.

## Stage 6 — SAS Mirror Manager preparation

1. Obtain SAS credentials and license files through the user's secure workflow; never put secrets in chat or commit them.
2. Install/use SAS Mirror Manager and calculate ESI and workload image disk requirements from the actual order and generated image manifest.
3. Mirror only after explicit approval and verify image digests/import process.

**Gate:** image download/import needs explicit approval.

## Stage 7 — ESI configuration and deployment

1. Build ESI configuration strictly from the matching guide; do not infer missing fields.
2. Keep ESI work directory and credentials restricted; use placeholders in repository examples.
3. Review rendered configuration and target namespace/storage selections.
4. Run ESI only after a separate explicit approval.

## Stage 8 — Post-deployment validation

Validate the operator, ESP services, companion applications, PVC binding/mounting, license status, event processing, logs and restart behavior. Document operational commands and recovery. Do not remove Kubernetes resources unless specifically approved.

## Approval checkpoints

- **Now:** Stage 2 preparation is approved. Before OS mutations, review a concrete command list and rollback plan; that approval has not been granted.
- Later stages require separate approvals for OS/package/service changes, Docker, K3s, storage provisioners, SAS image downloads/imports and ESI deployment, in accordance with `AGENTS.md`.
