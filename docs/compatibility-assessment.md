# Compatibility assessment

Assessment date: 2026-12-06. User-selected ESP target: LTS 2026.09. User-supplied ESI documentation `docs/espex.pdf` (v_076) reviewed. The user has decided that Oracle Linux Server 9.5 is accepted as supported for this project; this is the project premise and is no longer a blocker.

## Overall conclusion

**Project decision:** continue with Oracle Linux Server 9.5 in WSL2 as the accepted lab target. This records the user's decision and does not claim independent validation against a SAS support matrix. SAS's LTS 2026.09 release notes state that ESI can deploy all supported ESP releases; the exact host prerequisite guide still needs to be matched to the selected ESI image/order.

ESI installs into an already provisioned Kubernetes cluster. It deploys the ESP operator, metering server, ESP server and companion services such as Event Stream Manager/Studio, PostgreSQL, Keycloak and OAuth2 Proxy. This means ESI host prerequisites, cluster prerequisites, and workload storage requirements must be assessed separately. [SAS ESP Kubernetes guide, v_058](https://documentation.sas.com/api/collections/espcdc/v_058/docsets/espex/content/espex.pdf?locale=en)

## Findings by topic

| Topic | Assessment | Evidence classification |
|---|---|---|
| OS support | Accepted by the user as the project target; no longer an installation gate. | User project decision |
| WSL2 | Supplied target output has a WSL2 kernel and PID 1 systemd. | Confirmed by target output |
| ESI host tools | v_076 lists `base64`, `curl`, `cut`, `docker`, `grep`, `jq`, `kubectl`, `sha256sum`, `unzip`, and `yq`, plus SAS Mirror Manager. The supplied preflight says yq, Docker and kubectl are absent; it did not check `mirrormgr`. | Requirement confirmed from supplied guide; target availability confirmed only for checked commands |
| Host OS assumptions in guide | The v_076 work-environment section assumes RHEL 8. | Confirmed from guide; OL 9.5 remains user's accepted project premise, exact guide does not establish explicit OL9.5 WSL2 certification |
| Docker | Not installed in supplied target inventory. v_076 says Docker is used to manage containers and its ESI workflow runs through Docker. Daemon feasibility still requires validation after separately approved installation. | Requirement confirmed; target feasibility unverified |
| K3s/containerd | User's preferred design is K3s with bundled containerd; the supplied ESI v_076 guide requires Docker separately for ESI. cri-dockerd remains an alternative. | User architecture decision and guide requirement |
| systemd | PID 1 is `/sbin/init`; systemd reports `running`, and journald is active. | Confirmed by target output |
| cgroup CPU control | `cpu` is available at cgroup root but not enabled in `system.slice`; `CPUAccounting=yes` is not a request to enable the CPU controller on cgroup v2. | Normal lazy controller activation, not evidence of a WSL/kernel defect. K3s startup is not blocked by this finding alone; pod CPU enforcement must be enabled and validated |
| CNI / firewall | `iptables` 1.8.10 uses nf_tables; current tables are readable. `net.ipv4.ip_forward=0`; selected CNI behavior must be checked before K3s. | Target facts confirmed; forwarding disposition pending |
| RWO | Single-node local-path storage is a likely lab choice for RWO PVCs, subject to the exact ESI PVC manifest and successful tests. It provides node-local persistence, not shared storage. | Assumption pending exact release manifests |
| RWO | ESI v_076 requires an existing RWO StorageClass for PostgreSQL. | Confirmed from the matching supplied guide; backend not configured |
| RWX | ESI v_076 requires an existing RWX StorageClass for ESP project storage. The own-cluster guide does not state its claim size. Separately, broader order assets declare an ESP Studio PVC as RWX, 5Gi default; that size is not asserted as ESI's claim size. NFS module metadata and nfs-utils are present, but NFS service/mount/export and Kubernetes RWX are untested. | Access mode confirmed from guide; capacity/backend unverified |
| Ingress | User selected Contour. v_076 requires it to be deployed by the user and requires a user-provided TLS certificate secret for this choice. K3s bundled Traefik should be disabled; K3s ServiceLB can provide a LoadBalancer service for Envoy, but external WSL access remains to validate. | Guide requirement and user decision confirmed; deployment and reachability unverified |
| Resources | Output shows 7.7 GiB RAM, 8 vCPU and 71 GiB free on the Windows C: mount. Order-specific image size and actual VHD/host caps remain unknown. | Target snapshot confirmed; capacity adequacy unverified |

## RWX analysis

Do not treat a local-path StorageClass or one node's ordinary ext4 directory as RWX. Kubernetes lists the `hostPath` volume plugin as supporting RWO only, while NFS supports RWX. Access modes participate in PV/PVC matching and describe the backend's capability; simply putting `ReadWriteMany` in a claim does not make an ordinary directory shareable. ESI v_076 explicitly requires RWX for project storage. For this single-node lab, a Linux directory exported by an NFS server and an NFS dynamic provisioner/StorageClass is the simplest candidate; an external NFS server plus an in-cluster provisioner is the fallback. Neither has been implemented or proven. [Kubernetes PV access modes](https://kubernetes.io/docs/concepts/storage/persistent-volumes/), [Kubernetes hostPath guidance](https://kubernetes.io/docs/concepts/storage/volumes/#hostpath)

Running NFS server inside this Oracle Linux WSL distribution is a candidate: the kernel module file and nfs-utils exist. Its service is inactive and no server functionality was tested. WSL loopback/client-to-server behavior, export permissions, and Kubernetes RWX provisioning remain unverified. **Risk: high until validated.**

Before choosing storage, inspect the exact ESI release's generated PVCs and SAS storage guidance. The broader ESP documentation states that persistent volumes are required and describes one PV per tenant in the referenced deployment context, but that is not enough to infer ESI standalone access modes or sizes. [SAS ESP storage guidance](https://documentation.sas.com/api/collections/espcdc/v_053/docsets/espex/content/espex.pdf?locale=en)

## Required confirmations before implementation

1. Identify the ESI image/build for ESP LTS 2026.09 using SAS Mirror Manager; the ESI container is separate from the provided order ZIP.
2. Check for Docker, `yq`, `kubectl`, and `mirrormgr` in the target distro and identify documented install sources before approval.
3. Configure the K3s installation plan to disable bundled Traefik; deploy Contour and Envoy, provide the required TLS secret, and validate access through WSL.
4. Choose and test an RWX NFS backend/provisioner and an RWO StorageClass; read generated ESI PVC sizes before final sizing.
5. Re-run the target inventory to include `mirrormgr`; check current user's cgroup ancestry/controllers and swap state.
6. Confirm WSL VHD/host disk limits and image storage requirements before SAS mirroring.
7. After K3s installation, configure CPU control for its systemd unit using `CPUWeight=` (if CPU requests/limits are needed), confirm generated unit delegation, and test workload CPU limits.

## Sources

- [SAS ESP What's New, LTS 2026.09](https://documentation.sas.com/api/collections/espcdc/v_016/docsets/espwn/content/espwn.pdf?locale=en)
- [SAS ESP Kubernetes/ESI documentation v_076 specified by the user](https://documentation.sas.com/doc/en/espcdc/v_076/espex/n1h32i4ez0kadvn1rwbuiaclx2q4.htm#p0ne7aaxz22vcin1q5wbry9v5kky) (local PDF: [`docs/espex.pdf`](espex.pdf))
- [Microsoft: WSL systemd and per-distribution configuration](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)
- [Microsoft: Accessing network applications with WSL](https://learn.microsoft.com/en-us/windows/wsl/networking)
