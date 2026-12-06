# Stage 2 preparation — Oracle Linux 9.5

Updated: 2026-12-06 after reviewing the supplied SAS ESP documentation PDF `docs/espex.pdf` (v_076). User approved Stage 2 preparation. **That approval covers repository preparation and read-only/dry-run validation only; it does not authorize package installation or OS configuration changes.**

## Release baseline

- Target product: SAS Event Stream Processing **LTS 2026.09**.
- ESI is the installer, distinct from the ESP product release. SAS's LTS 2026.09 release notes state that ESI can deploy all supported ESP releases. For updates, SAS says to use the latest ESI container image. [SAS ESP What's New — LTS 2026.09](https://documentation.sas.com/api/collections/espcdc/v_016/docsets/espwn/content/espwn.pdf?locale=en)
- The user has supplied the 2026.09 order archive and confirmed it is the intended order for ESP Standalone via ESI. It identifies order `0BZQNW`, R/P release `20261204.1796421930386`, and contains deployment assets, including an ESP Studio PVC. It also bundles a license JWT and cert ZIP, which were not opened and are protected by `.gitignore`. The user supplied the v_076 guide as [`docs/espex.pdf`](espex.pdf); Poppler now extracts its text. The ESI runtime image is a separate artifact. See [order-data review](order-data-review.md).

## ESI v_076 requirements confirmed from supplied PDF

- The own-Kubernetes-cluster procedure requires a provisioned cluster and a pre-existing StorageClass using **RWO for PostgreSQL** and another using **RWX for ESP project storage**. It does not specify their capacities in this procedure. The 5Gi ESP Studio claim in the order's general SAS Viya assets is separate evidence and is not asserted as the ESI standalone claim size.
- The own-cluster procedure requires an ingress controller deployed by the user: `ingress-nginx` (default) or `contour`. The user selected Contour and must provide its TLS certificate secret. K3s's bundled Traefik is not one of those options and should be disabled in the K3s install plan.
- Work environment requirements list `base64`, `curl`, `cut`, `docker`, `grep`, `jq`, `kubectl`, `sha256sum`, `unzip`, and `yq`; they also require SAS Mirror Manager. The guide assumes RHEL 8. This project's OL 9.5 premise remains user-accepted, but the guide's stated host environment differs.
- The ESI working directory can contain credentials and encryption keys; the guide uses `umask 0077`. The guide's sample configuration requires order/API credentials, a namespace, an FQDN, the two storage class names, and a kubeconfig. Do not create a populated config in the repository or put credentials in chat.
- ESI is run as a Docker-managed container. Docker is therefore a required host-side tool for the documented procedure; K3s can continue to use its bundled containerd for Kubernetes workloads. Mirror Manager is used separately to identify the ESI image and registry credentials. This does not authorize pulling images or running ESI.
- The user-installed `poppler-utils` enabled local extraction without requesting a PDF password.

## Read-only target evidence

From the user-provided `scripts/stage2-preflight.txt`:

- Oracle Linux Server 9.5, WSL2 kernel, x86_64; PID 1 is systemd and `systemctl is-system-running` reports `running`.
- cgroup v2 is mounted read-write. The normal user process is in `/non-systemd`; that cgroup exposes only `memory pids`. Root and `system.slice` `cgroup.subtree_control` contain only `memory pids`; `system.slice/cgroup.controllers` also lists only `memory pids`. The kernel root lists `cpu` as available. This is expected when no CPU resource-control property activates it: on cgroup v2 `CPUAccounting=yes` has no effect because CPU usage accounting is always available. Thus the output does not show a systemd/WSL fault, and this finding alone does not block K3s startup. CPU resource requests/limits for pods must still be validated after enabling CPU control for the K3s unit. Docker operation remains unvalidated.

The user accepts this cgroup finding as satisfied for proceeding with K3s installation/start. It is not approval to install K3s or change systemd settings; pod CPU resource enforcement remains to validate later.
- `iptables` 1.8.10 uses the `nf_tables` backend; table reads succeed. `net.ipv4.ip_forward=0`.
- `/proc/swaps` lists `/dev/sdc`, 2 GiB, with 0 used. Swap is active/configured but idle at the snapshot. Its handling must be checked against the selected K3s/Kubernetes version; do not disable it without approval.
- The supplied preflight inventory reports `base64`, `curl`, `cut`, `grep`, `jq`, `sha256sum`, and `unzip`; `yq`, `docker`, and `kubectl` are missing. The guide also requires SAS Mirror Manager (`mirrormgr`); the old inventory script did not check it. Its presence in the target distro is unverified.
- About 7.7 GiB RAM, 8 vCPU, and 71 GiB free on the Windows C: mount. Order-specific image size and actual VHD/host free capacity are not known.
- `nfs-utils` and the `nfs`/`nfsd` module files exist; `nfs-server.service` is inactive and no NFS mount/export test was run. RWX remains unresolved.

The preflight ran as UID 1000 (`alexbashiot`), so the output reflects the intended non-root user context. Its cgroup path is `/non-systemd`, not a systemd user slice. The supplied output confirms CPU control is not enabled for the system service subtree.

## Prepared artifact

[`scripts/stage2-preflight.sh`](../scripts/stage2-preflight.sh) is an executable, read-only preflight. It reports user identity, OS/systemd, cgroup ancestor controllers, `/proc/swaps`, forwarding sysctls, resources, and command availability. It has no install/apply mode and performs no external DNS or registry checks.

Run inside the already-running `OracleLinux_9_5` distro as the configured regular user:

```bash
./scripts/stage2-preflight.sh
```

This command only reads system state. It does not need `sudo`; rollback is not applicable because it makes no changes. Its output should be saved as `scripts/stage2-preflight.txt` only if the user wants a persistent report; the script itself does not write that file.

## Package and configuration decision

No package-install command is proposed yet. The inventory shows `yq` missing, but the correct executable variant, version, repository/source, and 2026.09 requirement have not been verified from the matching SAS order guide. Docker and kubectl are reserved for later stages. No speculative `dnf install yq` is included.

No changes to `net.ipv4.ip_forward`, swap, cgroups, services, repositories, firewall, or WSL configuration are proposed now. First compare the read-only preflight with the exact selected K3s/CNI and ESI requirements. Any required mutation will be sent as a separate approval request with exact commands, expected changes, risks, and rollback.

## Remaining Stage 2 gates

1. Treat the absent CPU controller as an unenabled resource-control feature, not a confirmed platform defect. After K3s exists, use a supported systemd `CPUWeight=` property for its service (verify the generated unit delegates cgroups), then check controller propagation and pod CPU limits. This OS configuration change needs separate approval. [systemd resource control](https://www.freedesktop.org/software/systemd/man/252/systemd.resource-control.html), [Oracle Linux 9 cgroup v2 guide](https://docs.oracle.com/en/operating-systems/oracle-linux/9/systemd/SystemdMngCgroupsV2.html), [K3s requirements](https://docs.k3s.io/installation/requirements)
2. Obtain the exact ESI image/build for ESP LTS 2026.09, using SAS Mirror Manager as documented. Do not download it until separately approved.
3. Configure the K3s plan to disable bundled Traefik, deploy Contour/Envoy, provide the TLS certificate secret, and validate access through K3s ServiceLB through WSL before ESI.
4. Choose and technically validate an RWX backend plan before installing K3s; NFS in or outside WSL remains untested. The ESI own-cluster guide explicitly requires RWX for project storage and RWO for PostgreSQL, but gives no capacities there. A pair of bare directories is insufficient; an NFS export and provisioner are the likely RWX path. Do not install a provisioner yet.
5. Check target availability of all listed tools, including `mirrormgr`, and identify authoritative installation sources/versions from the matching SAS and component documentation.
6. Confirm image mirror size against Windows C: free space before any download.
7. Submit any exact OS package or configuration commands for separate approval. Do not begin Docker, K3s, storage provisioning, SAS image download, or ESI workflows under this Stage 2 preparation approval.

## Future ESI configuration note

LTS 2026.09 notes announce a changed SAS Viya Orders API authentication method and AES-256-GCM encryption for sensitive ESI configuration values. Before the later ESI configuration stage, use the matching 2026.09 instructions and do not reuse older credential or encryption procedures. [SAS ESP What's New — LTS 2026.09](https://documentation.sas.com/api/collections/espcdc/v_016/docsets/espwn/content/espwn.pdf?locale=en)
