# Proposed architecture

Status: accepted lab direction; Stage 2 preparation only. Target ESP release is LTS 2026.09. No services or cluster components have been installed.

## Recommendation

For a lab that remains inside the requested Oracle Linux 9.5 WSL2 distribution, use a single-node K3s cluster with K3s-managed containerd for Kubernetes workloads. Keep Docker Engine as a separately managed host-side dependency for the ESI v_076 workflow. Use local-path storage for RWO claims only when the exact ESP ESI manifests allow it. Provide RWX via a separate, reachable NFS server and an appropriate Kubernetes provisioner after confirming actual ESI PVC details.

The user has directed that OL 9.5 WSL2 is treated as the supported target for this project. The supplied target output confirms systemd and core kernel/runtime prerequisites; remaining cgroup, swap, forwarding, storage and resource sizing gates are tracked below.

## Logical view

```text
Windows 11 host
└── WSL2: dedicated Oracle Linux 9.5 distro (accepted project target)
    ├── systemd (confirmed running)
    ├── Docker Engine / CLI (standalone host dependency required by ESI v_076)
    └── K3s single node
        ├── containerd (Kubernetes runtime)
        ├── CNI / service networking (iptables-nft works; IPv4 forwarding currently 0)
        ├── K3s local-path StorageClass → RWO candidate
        ├── NFS export backed by a Linux directory + NFS provisioner → RWX candidate
        ├── Contour + Envoy (user-selected ESI ingress)
        └── SAS ESP ESI workloads (only after release and support checks)

External shared NFS server ── WSL networking / export access (unverified alternative)
```

## Decisions and constraints

- **Cluster scope:** single node, lab only. No HA or production resilience.
- **Runtime split:** K3s bundled containerd for Kubernetes pods; separate Docker Engine is required by the supplied ESI v_076 work-environment instructions. cri-dockerd remains an alternative, not the default.
- **RWO:** ESI v_076 explicitly requires an existing RWO StorageClass for PostgreSQL. K3s's bundled local-path StorageClass is a candidate for this single-node lab, subject to the actual generated PVC and successful testing. Its data is node-local and does not survive loss/recreation of the distro's VHD unless separately backed up.
- **RWX:** ESI v_076 explicitly requires an existing RWX StorageClass for ESP project storage, but the own-cluster procedure does not state its PVC capacity. A plain directory/hostPath does not provide the required Kubernetes RWX capability: Kubernetes documents hostPath PVs as RWO only. The candidate for this lab is a Linux directory exported by NFS and an NFS provisioner/StorageClass. In-guest NFS is not yet validated; `nfsd` module metadata and nfs-utils exist, but the service is inactive and no server/client/PVC test has run. External NFS remains an alternative. See [order-data review](order-data-review.md).
- **Ingress:** the user selected Contour. ESI v_076 requires a user-provisioned Contour controller before ESI and a user-provided TLS certificate secret. K3s's bundled Traefik should be disabled so Contour is the intended ingress. K3s ServiceLB is a candidate for Contour Envoy's LoadBalancer service; WSL/Windows reachability still needs validation. No network changes have been made.
- **Networking:** target output shows WSL virtual interface `172.18.202.179/20`; exact WSL network mode is unconfirmed. IPv4 forwarding is disabled and needs disposition against the selected CNI.
- **Resources:** snapshot is 8 vCPU and 7.7 GiB RAM; Windows C: mount has 71 GiB free. Compare with actual order image size and VHD/host caps before mirroring.
- **Release gate:** use the exact ESI image/build and its guide for ESP LTS 2026.09; no support confirmation blocks the user's accepted OL 9.5 project target.

## Risk register

| Risk | Severity | Mitigation / gate |
|---|---|---|
| CPU controller is not yet enabled under `system.slice` | Medium | After K3s is installed, enable CPU control with its systemd resource property (`CPUWeight=`), verify controller delegation, and validate pod CPU limits before depending on them |
| IPv4 forwarding is disabled; swap is not fully reported | High | Review selected K3s/CNI requirements and read `/proc/swaps`; request approval before any changes |
| ESI-required project RWX storage has no validated backend | High | Decide external versus in-distro NFS path and validate RWX before deploying SAS; no server or provisioner has been installed |
| 71 GiB free on Windows C: may be tight for image mirroring | High | Confirm image order size and Windows/VHD capacity before downloading images |
| Target tool inventory is incomplete (yq, Docker, kubectl missing; mirrormgr not checked) | Medium-high | Check tool availability/version and confirm install sources before package changes |
| Contour ingress and external access are not deployed/validated | High | Disable K3s Traefik, deploy Contour/Envoy and validate WSL-to-Envoy access before ESI |
| WSL network mode/firewall affects ingress or external storage | Medium-high | Verify reachability before any network changes |
| Local-path data is tied to one WSL node/VHD | Medium | Define backup/recovery for lab data and avoid treating local-path as shared storage |

## Alternatives

1. **Preferred:** single-node K3s with bundled containerd, separately managed Docker Engine for ESI v_076, and Contour/Envoy for ingress.
2. **Storage alternative:** external NFS plus an appropriate CSI provisioner if in-guest NFS cannot meet RWX needs.

## Evidence classification

- **Confirmed from supplied target output:** WSL2 kernel, OL 9.5, x86_64, systemd running, cgroup v2 rw mount, iptables-nft, 8 vCPU, 7.7 GiB RAM.
- **Assumptions:** single-node K3s is suitable for the lab; local-path can satisfy compatible RWO claims; NFS can be configured for RWX.
- **Unverified:** CPU controller delegation to K3s service/pods after setting a CPU resource property, CNI forwarding behavior, NFS server/client operation, ESI PVC capacities and actual generated claims, VHD/host capacity.
- **Risks:** pod CPU limits unavailable until CPU controller is enabled and validated; IPv4 forwarding disabled; limited free Windows disk; unresolved RWX behavior.
