# Compatibility assessment

Assessment date: 2026-12-07. User-selected ESP target: LTS 2026.09. User-supplied ESI documentation `docs/espex.pdf` (v_076) reviewed. The user has decided that Oracle Linux Server 9.5 is accepted as supported for this project; this is the project premise and is no longer a blocker.

## Overall conclusion

**Project decision:** continue with Oracle Linux Server 9.5 in WSL2 as the accepted lab target. This records the user's decision and does not claim independent validation against a SAS support matrix. SAS's LTS 2026.09 release notes state that ESI can deploy all supported ESP releases; the exact host prerequisite guide still needs to be matched to the selected ESI image/order.

ESI installs into an already provisioned Kubernetes cluster. It deploys the ESP operator, metering server, ESP server and companion services such as Event Stream Manager/Studio, PostgreSQL, Keycloak and OAuth2 Proxy. This means ESI host prerequisites, cluster prerequisites, and workload storage requirements must be assessed separately. Source: the user-supplied [SAS ESP Kubernetes/ESI guide v_076](https://documentation.sas.com/doc/en/espcdc/v_076/espex/n1h32i4ez0kadvn1rwbuiaclx2q4.htm#p0ne7aaxz22vcin1q5wbry9v5kky) and local [`docs/espex.pdf`](espex.pdf).

## Findings by topic

| Topic | Assessment | Evidence classification |
|---|---|---|
| OS support | Accepted by the user as the project target; no longer an installation gate. | User project decision |
| WSL2 | Supplied target output has a WSL2 kernel and PID 1 systemd. | Confirmed by target output |
| ESI host tools | v_076 lists `base64`, `curl`, `cut`, `docker`, `grep`, `jq`, `kubectl`, `sha256sum`, `unzip`, and `yq`, plus SAS Mirror Manager. The 2026-12-06 preflight found Docker, kubectl, yq, and mirrormgr absent; Docker was installed on 2026-12-07. | Requirement and dated availability confirmed |
| Host OS assumptions in guide | The v_076 work-environment section assumes RHEL 8. | Confirmed from guide; OL 9.5 remains user's accepted project premise, exact guide does not establish explicit OL9.5 WSL2 certification |
| Docker | Docker CE 29.10.1 and CLI are installed; service is enabled and active. `sudo docker version` reaches the daemon. The regular user cannot access `/var/run/docker.sock`; using `sudo docker` is the accepted operating practice, and no docker-group membership change is planned. | Installed and daemon verified; ESI invocation as root still needs validation |
| Kubernetes version | ESI v_076 own-cluster procedure does not state a range. General SAS LTS 2026.09 notes specify Kubernetes 1.34.x–1.36.x. User prefers a March 2026 build; proposed pin is K3s `v1.34.6+k3s1` (March 28), while `v1.34.13+k3s1` was listed November 3 as a later patch. Recheck SAS applicability and advisories before install. | General SAS platform range confirmed; exact ESI/K3s build support unverified; older patch carries maintenance risk |
| K3s/containerd | User's preferred design is K3s with bundled containerd; the supplied ESI v_076 guide requires Docker separately for ESI. cri-dockerd remains an alternative. | User architecture decision and guide requirement |
| systemd | PID 1 is `/sbin/init`; systemd reports `running`, and journald is active. | Confirmed by target output |
| cgroup CPU control | `cpu` is available at cgroup root but not enabled in `system.slice`; `CPUAccounting=yes` is not a request to enable the CPU controller on cgroup v2. | Normal lazy controller activation, not evidence of a WSL/kernel defect. K3s startup is not blocked by this finding alone; pod CPU enforcement must be enabled and validated |
| CNI / firewall | `iptables` 1.8.10 uses nf_tables; current tables are readable. IPv4 forwarding was `0`; following user approval it is now `1` and persistently set in `/etc/sysctl.d/90-k3s.conf`. K3s/Flannel traffic remains untested. | Setting applied and verified; cluster networking unverified |
| RWO | Single-node local-path storage is a likely lab choice for RWO PVCs, subject to the exact ESI PVC manifest and successful tests. It provides node-local persistence, not shared storage. | Assumption pending exact release manifests |
| RWO | ESI v_076 requires an existing RWO StorageClass for PostgreSQL. | Confirmed from the matching supplied guide; backend not configured |
| RWX | ESI v_076 requires an existing RWX StorageClass for ESP project storage. The own-cluster guide does not state its claim size. Separately, broader order assets declare an ESP Studio PVC as RWX, 5Gi default; that size is not asserted as ESI's claim size. NFS module metadata and nfs-utils are present, but NFS service/mount/export and Kubernetes RWX are untested. | Access mode confirmed from guide; capacity/backend unverified |
| Ingress | User selected Contour. SAS LTS 2026.09 notes require Contour 1.33.0 or later; Contour 1.33.7 is listed as tested with Kubernetes 1.34. ESI v_076 requires a user-deployed Contour and TLS secret. Plan to disable K3s Traefik, retain ServiceLB, and validate external WSL access. | Version baseline and Contour/Kubernetes test pairing identified; deployment/reachability unverified |
| Resources | Direct 2026-12-06 output shows 7.7 GiB RAM, 8 vCPU and 62 GiB free on the Windows C: mount. Order-specific image size and actual VHD/host caps remain unknown. | Target snapshot confirmed; capacity adequacy unverified |
| NFS backend | User selected an NFS server inside Oracle Linux WSL, backed by a dedicated Linux directory; Kubernetes SIG Storage NFS CSI is the candidate dynamic provisioner. NFS service/export/mount and permissions have not been tested. | User design choice; feasibility unverified |
| Hostname | User selected `espone` as node name. Proposed ESI FQDN is `espone.test`, with matching certificate SAN; this is a local-use proposal, not configured DNS. Windows hosts mapping is deferred until endpoint validation; a WSL NAT address can change. | Node name confirmed; proposed FQDN and client resolution unverified |

## RWX analysis

Do not treat a local-path StorageClass or one node's ordinary ext4 directory as RWX. Kubernetes lists the `hostPath` volume plugin as supporting RWO only, while NFS supports RWX. Access modes participate in PV/PVC matching and describe the backend's capability; simply putting `ReadWriteMany` in a claim does not make an ordinary directory shareable. ESI v_076 explicitly requires RWX for project storage. The user selected an NFS server in the Oracle Linux WSL distribution, backed by a dedicated Linux directory, plus dynamic provisioning using the Kubernetes SIG Storage NFS CSI driver. The driver requires an existing configured NFSv3/v4 server and creates a subdirectory per PVC; upstream currently lists release v4.13.6 as GA for Kubernetes 1.21+, which covers SAS's 1.34–1.36 platform range. This is upstream compatibility, not SAS certification of the storage driver. The OL WSL server/export/mount/provisioning path remains untested. [NFS CSI driver compatibility and requirements](https://github.com/kubernetes-csi/csi-driver-nfs), [Kubernetes PV access modes](https://kubernetes.io/docs/concepts/storage/persistent-volumes/)

Running NFS server inside this Oracle Linux WSL distribution is the user's selected design. The kernel module file and nfs-utils exist, but the service is inactive and no server functionality was tested. WSL loopback/client-to-server behavior, export permissions, and Kubernetes RWX provisioning remain unverified. **Risk: high until validated.**

Before choosing storage, inspect the exact ESI release's generated PVCs and SAS storage guidance. The broader ESP documentation states that persistent volumes are required and describes one PV per tenant in the referenced deployment context, but that is not enough to infer ESI standalone access modes or sizes. [SAS ESP storage guidance](https://documentation.sas.com/api/collections/espcdc/v_053/docsets/espex/content/espex.pdf?locale=en)

## Required confirmations before implementation

1. Obtain the ESI image/build for ESP LTS 2026.09 using SAS Mirror Manager; the ESI container is separate from the provided order ZIP.
2. Docker's official Oracle Linux 9 instructions are identified in `docs/stage3-installation-plan.md`; `yq` source/version/checksum and SAS Mirror Manager acquisition instructions still need authoritative selection. K3s supplies kubectl after installation; validate the ESI invocation path.
3. Use the proposed K3s `v1.34.6+k3s1` only after confirming current advisories and that the general SAS 1.34–1.36 range applies to this standalone topology. Disable bundled Traefik, retain ServiceLB, deploy a compatible Contour release and Envoy, prepare the required TLS secret, and validate access through WSL.
4. Configure the selected in-distro NFS server on a dedicated Linux directory and the NFS CSI driver/StorageClass. Validate NFS server/client function and RWX PVC access from multiple pods; use K3s local-path for RWO and read generated ESI PVC sizes before final sizing.
5. Review and approve exact package/configuration commands before OS changes; prepared command sets A and B are in `docs/stage3-installation-plan.md`. The target inventory already checked `mirrormgr`, cgroups, and swap.
6. Confirm WSL VHD/host disk limits and image storage requirements before SAS mirroring.
7. After K3s installation, configure CPU control for its systemd unit using `CPUWeight=` (if CPU requests/limits are needed), confirm generated unit delegation, and test workload CPU limits.

## Sources

- [SAS ESP What's New, LTS 2026.09](https://documentation.sas.com/api/collections/espcdc/v_016/docsets/espwn/content/espwn.pdf?locale=en)
- [SAS ESP Kubernetes/ESI documentation v_076 specified by the user](https://documentation.sas.com/doc/en/espcdc/v_076/espex/n1h32i4ez0kadvn1rwbuiaclx2q4.htm#p0ne7aaxz22vcin1q5wbry9v5kky) (local PDF: [`docs/espex.pdf`](espex.pdf))
- [Microsoft: WSL systemd and per-distribution configuration](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)
- [Microsoft: Accessing network applications with WSL](https://learn.microsoft.com/en-us/windows/wsl/networking)
