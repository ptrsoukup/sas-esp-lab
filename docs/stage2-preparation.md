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

## Direct target verification (2026-12-06)

I ran `./scripts/stage2-preflight.sh` directly in the running `OracleLinux_9_5` WSL distribution as UID 1000 (`alexbashiot`). The command was read-only, used no sudo, and did not save output. This run returned a real systemd PID 1 and a reachable systemd bus, unlike the restricted inspection sandbox.

- Confirmed: Oracle Linux Server 9.5, WSL2 kernel `6.18.58.1-microsoft-standard-WSL2`, x86_64; systemd 252 is PID 1 and `systemctl is-system-running` reports `running`.
- Confirmed: cgroup v2 is mounted read-write. Kernel root controllers include `cpu`, while `/non-systemd`, `system.slice`, and `user.slice` expose only `memory pids`. The user accepts this as non-blocking for K3s startup; pod CPU enforcement remains a later validation.
- Confirmed: `net.ipv4.ip_forward=0`; bridge netfilter IPv4/IPv6 values are `1`. Swap is 2 GiB and unused at the snapshot.
- Confirmed capacity snapshot: 7.7 GiB RAM, 8 CPUs, Linux root filesystem has 951 GiB available in the WSL view, and Windows C: mount has 62 GiB available. The WSL VHD maximum remains unverified.
- Confirmed command availability: `base64`, `curl`, `cut`, `grep`, `jq`, `sha256sum`, and `unzip` are present. `docker`, `kubectl`, `mirrormgr`, and `yq` are not found in PATH.
- Not rechecked by this script: NFS module/service/export behavior, network reachability, DNS for a proposed ESP FQDN, and available ESI image size.

Earlier target evidence from `scripts/stage2-preflight.txt`:

- Oracle Linux Server 9.5, WSL2 kernel, x86_64; PID 1 is systemd and `systemctl is-system-running` reports `running`.
- cgroup v2 is mounted read-write. The normal user process is in `/non-systemd`; that cgroup exposes only `memory pids`. Root and `system.slice` `cgroup.subtree_control` contain only `memory pids`; `system.slice/cgroup.controllers` also lists only `memory pids`. The kernel root lists `cpu` as available. This is expected when no CPU resource-control property activates it: on cgroup v2 `CPUAccounting=yes` has no effect because CPU usage accounting is always available. Thus the output does not show a systemd/WSL fault, and this finding alone does not block K3s startup. CPU resource requests/limits for pods must still be validated after enabling CPU control for the K3s unit. Docker operation remains unvalidated.

The user accepts this cgroup finding as satisfied for proceeding with K3s installation/start. It is not approval to install K3s or change systemd settings; pod CPU resource enforcement remains to validate later.
- `iptables` 1.8.10 uses the `nf_tables` backend; table reads succeed. `net.ipv4.ip_forward=0`.
- `/proc/swaps` lists `/dev/sdc`, 2 GiB, with 0 used. Swap is active/configured but idle at the snapshot. Its handling must be checked against the selected K3s/Kubernetes version; do not disable it without approval.
- The earlier supplied preflight reported `base64`, `curl`, `cut`, `grep`, `jq`, `sha256sum`, and `unzip`; `yq`, `docker`, and `kubectl` were missing. The direct run additionally confirms `mirrormgr` is not found.
- The earlier supplied snapshot showed 71 GiB free on Windows C:. The direct run now shows 62 GiB. Order-specific image size and actual VHD/host free capacity are not known.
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

No package-install command is proposed yet. The v_076 guide confirms that Docker, `yq`, kubectl, and SAS Mirror Manager are required, and the direct preflight confirms they are absent. Their authoritative installation sources and versions still need to be identified before proposing package commands. No speculative package names or sources are included.

No changes to `net.ipv4.ip_forward`, swap, cgroups, services, repositories, firewall, or WSL configuration are proposed now. First compare the read-only preflight with the exact selected K3s/CNI and ESI requirements. Any required mutation will be sent as a separate approval request with exact commands, expected changes, risks, and rollback.

## Remaining Stage 2 gates

1. Treat the absent CPU controller as an unenabled resource-control feature, not a confirmed platform defect. After K3s exists, use a supported systemd `CPUWeight=` property for its service (verify the generated unit delegates cgroups), then check controller propagation and pod CPU limits. This OS configuration change needs separate approval. [systemd resource control](https://www.freedesktop.org/software/systemd/man/252/systemd.resource-control.html), [Oracle Linux 9 cgroup v2 guide](https://docs.oracle.com/en/operating-systems/oracle-linux/9/systemd/SystemdMngCgroupsV2.html), [K3s requirements](https://docs.k3s.io/installation/requirements)
2. Obtain the exact ESI image/build for ESP LTS 2026.09, using SAS Mirror Manager as documented. Do not download it until separately approved.
3. The user selected Contour and an NFS server inside Oracle Linux WSL. Prepare a K3s plan that disables Traefik, retains ServiceLB, deploys Contour/Envoy, and uses a local hosts mapping for the chosen FQDN after verifying endpoint addressing. No Windows hosts entry is authorized or created yet.
4. Use K3s local-path for RWO and evaluate the Kubernetes SIG Storage NFS CSI driver for RWX. It needs a functioning NFSv3/v4 server before dynamic provisioning; the WSL NFS service/export/mount path remains untested. A pair of bare directories alone is insufficient.
5. Check target availability of all listed tools, including `mirrormgr`, and identify authoritative installation sources/versions from the matching SAS and component documentation.
6. Confirm image mirror size against Windows C: free space before any download.
7. Submit any exact OS package or configuration commands for separate approval. Do not begin Docker, K3s, storage provisioning, SAS image download, or ESI workflows under this Stage 2 preparation approval.

## Future ESI configuration note

LTS 2026.09 notes announce a changed SAS Viya Orders API authentication method and AES-256-GCM encryption for sensitive ESI configuration values. Before the later ESI configuration stage, use the matching 2026.09 instructions and do not reuse older credential or encryption procedures. [SAS ESP What's New — LTS 2026.09](https://documentation.sas.com/api/collections/espcdc/v_016/docsets/espwn/content/espwn.pdf?locale=en)
