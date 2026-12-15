# Proposed architecture

Status: K3s and Contour/Envoy are installed; the temporary route has been validated from WSL and Windows. NFSv4.0 host storage and NFS CSI v4.13.6 are installed and healthy; the generic Kubernetes RWX smoke test passed; SAS ESI claim compatibility, SAS FQDN TLS and SAS deployment remain pending. Target ESP release is LTS 2026.09.

## Recommendation

For this single-node lab, use K3s with its bundled containerd for Kubernetes workloads and a separate Docker Engine for ESI v_076. Use K3s `local-path` for RWO PostgreSQL storage, subject to the actual generated claim. Host the RWX NFS server inside the Oracle Linux WSL distribution, backed by a dedicated Linux directory, and use the Kubernetes SIG Storage NFS CSI driver to provision subdirectories for ESP project claims. The NFS server/export and NFS CSI v4.13.6 are installed and healthy; host identity mapping passed. The test RWX StorageClass/PVC and two-pod cross-read validation passed. Validate the ESI-generated claim and workload permissions before ESI.

The user has directed that OL 9.5 WSL2 is treated as the supported target for this project. The supplied target output confirms systemd and core kernel/runtime prerequisites; remaining cgroup, swap, forwarding, storage and resource sizing gates are tracked below.

## Logical view

```text
Windows 11 host
└── WSL2: dedicated Oracle Linux 9.5 distro (accepted project target)
    ├── systemd (confirmed running)
    ├── Docker Engine / CLI (installed; use through sudo)
    └── K3s single node (`espone`, `v1.36.7+k3s1`)
        ├── containerd (Kubernetes runtime)
        ├── CNI / service networking (iptables-nft works; IPv4 forwarding is enabled)
        ├── K3s local-path StorageClass → RWO candidate
        ├── local NFS server exporting a dedicated Linux directory
        │   └── NFS CSI v4.13.6 → planned RWX StorageClass (not yet tested)
        ├── Contour + Envoy (user-selected ESI ingress)
        └── SAS ESP ESI workloads (only after release and support checks)

Windows hosts mapping for the chosen ESP FQDN (planned; requires WSL endpoint validation)
```

## Decisions and constraints

- **Cluster scope:** single node, lab only. No HA or production resilience.
- **Runtime split:** K3s bundled containerd for Kubernetes pods; separate Docker Engine is required by the supplied ESI v_076 work-environment instructions. cri-dockerd remains an alternative, not the default.
- **RWO:** ESI v_076 explicitly requires an existing RWO StorageClass for PostgreSQL. K3s's bundled local-path StorageClass is a candidate for this single-node lab, subject to the actual generated PVC and successful testing. Its data is node-local and does not survive loss/recreation of the distro's VHD unless separately backed up.
- **RWX:** ESI v_076 explicitly requires an existing RWX StorageClass for ESP project storage, but the own-cluster procedure does not state its PVC capacity. A plain directory/hostPath does not provide Kubernetes RWX; Kubernetes documents hostPath PVs as RWO only. User selected an NFS server in this WSL distribution, backed by a dedicated Linux directory, with the NFS CSI driver creating per-claim subdirectories. The NFSv4.0 loopback server and all-squash host identity mapping are configured and host-tested. NFS CSI v4.13.6 is installed with healthy controller/node pods. The test StorageClass/PVC provisioned successfully and two pods passed cross-read validation. SAS workload permissions and ESI claim compatibility remain untested. The NFS CSI driver requires an already configured NFSv3/v4 server. [Kubernetes hostPath/access modes](https://kubernetes.io/docs/concepts/storage/persistent-volumes/), [NFS CSI driver](https://github.com/kubernetes-csi/csi-driver-nfs). See [order-data review](order-data-review.md).
- **Ingress:** Contour v1.33.8 and Envoy v1.38.9 are installed. The release is upstream-tested with Kubernetes 1.35–1.37, including this K3s v1.36 cluster; SAS LTS 2026.09 requires Contour 1.33.0 or later. ESI v_076 requires Contour and a user-provided TLS secret but does not give a separate ESI compatibility matrix. The upstream Envoy hostPorts 80/443 conflicted with K3s ServiceLB hostPorts when paired with a LoadBalancer Service, so the applied Kustomize overlay uses a ClusterIP service and keeps Envoy hostPorts. Pods are Ready and services have endpoints. The temporary HTTP route was validated from WSL and Windows; the SAS FQDN route and TLS remain untested. See [Contour installation record](contour-installation-plan.md), [Contour v1.33.8](https://github.com/projectcontour/contour/releases/tag/v1.33.8), [SAS LTS 2026.09 requirements](https://documentation.sas.com/api/collections/sasadmincdc/v_060/docsets/itopswn/content/itopswn.pdf?locale=en), and [K3s networking](https://docs.k3s.io/networking/networking-services).
- **Names:** the user selected `espone` as the K3s node name. ESI v_076 requires an FQDN; proposed lab name is `espone.test` with a matching TLS certificate SAN. A Windows hosts mapping is a later user action only after the WSL ingress endpoint is validated. No hosts file or DNS entry has been changed.
- **K3s:** installed `v1.36.7+k3s1`; node `espone` is Ready. The initially considered `v1.34.6+k3s1` was not installed because Kubernetes 1.34 reached end of life. The installed v1.36 release is within the general SAS 2026.09 Kubernetes range, while v_076 does not specify ESI-specific Kubernetes versions. [K3s v1.36 release notes](https://docs.k3s.io/release-notes/v1.36.X), [Kubernetes 1.36 release status](https://kubernetes.io/releases/1.36/)
- **Networking:** target output shows WSL virtual interface `172.18.202.179/20`; exact WSL network mode is unconfirmed. IPv4 forwarding is now enabled persistently for the planned pod routing; validate actual CNI traffic after K3s installation.
- **Resources:** latest preflight snapshot is 8 vCPU, 7.7 GiB RAM and 62 GiB free on the Windows C: mount. Compare with actual order image size and VHD/host caps before mirroring.
- **Release gate:** use the exact ESI image/build and its guide for ESP LTS 2026.09; no support confirmation blocks the user's accepted OL 9.5 project target.

## Risk register

| Risk | Severity | Mitigation / gate |
|---|---|---|
| CPU controller is not yet enabled under `system.slice` | Medium | After K3s is installed, enable CPU control with its systemd resource property (`CPUWeight=`), verify controller delegation, and validate pod CPU limits before depending on them |
| Pod networking and swap need runtime validation | Medium-high | IPv4 forwarding is enabled. Validate CNI traffic after K3s install; keep swap unchanged until actual K3s kubelet config/logs are checked. |
| SAS ESI RWX claim compatibility is unverified | High | Host NFS, CSI, and a generic two-pod RWX test passed; validate ESI claim compatibility and SAS workload permissions before deploying SAS |
| 62 GiB free on Windows C: may be tight for image mirroring | High | Confirm image order size and Windows/VHD capacity before downloading images |
| ESI tool inventory is incomplete (`yq` absent; Mirror Manager v0.41.0 is local under `config/mirrormgr/`, not on PATH) | Medium-high | Docker and K3s kubectl are present; SAS-internal output identified the x64 ESI image, which must be downloaded and transferred |
| SAS FQDN route and TLS are not validated | High | Contour v1.33.8/Envoy v1.38.9 are installed and healthy; the temporary route passed from WSL and Windows. Validate the SAS FQDN and certificate before ESI |
| WSL network mode/firewall affects ingress or external storage | Medium-high | Verify reachability before any network changes |
| Local-path data is tied to one WSL node/VHD | Medium | Define backup/recovery for lab data and avoid treating local-path as shared storage |

## Alternatives

1. **Preferred:** single-node K3s with bundled containerd, separately managed Docker Engine for ESI v_076, and Contour/Envoy for ingress.
2. **Storage alternative:** external NFS plus an appropriate CSI provisioner if in-guest NFS cannot meet RWX needs.

## Evidence classification

- **Confirmed from supplied target output:** WSL2 kernel, OL 9.5, x86_64, systemd running, cgroup v2 rw mount, iptables-nft, 8 vCPU, 7.7 GiB RAM.
- **Assumptions:** single-node K3s is suitable for the lab; local-path can satisfy compatible RWO claims; the generic NFS CSI RWX test is representative of the SAS claim.
- **Unverified:** CPU controller delegation to K3s service/pods after setting a CPU resource property, CNI forwarding behavior, ESI-generated NFS CSI claim compatibility and SAS workload permissions, ESI PVC capacities and actual generated claims, FQDN resolution and WSL endpoint access, VHD/host capacity.
- **Risks:** pod CPU limits unavailable until CPU controller is enabled and validated; Docker socket requires sudo for this user; limited free Windows disk; unresolved SAS-specific RWX compatibility.
