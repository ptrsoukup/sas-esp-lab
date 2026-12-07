# System discovery — target-context results

Updated: 2026-12-06 from user-provided Stage 1 output and a direct read-only run of [`scripts/stage2-preflight.sh`](../scripts/stage2-preflight.sh) in the running target distro. The target product release is SAS ESP LTS 2026.09. No packages, services, OS configuration, Kubernetes resources, SAS images, or ESI workflows were changed or started during this discovery.

## Evidence labels

- **Confirmed fact** — directly present in the supplied target-context command output.
- **Assumption** — plausible interpretation that still needs a direct check.
- **Unverified** — output does not establish the result.
- **Risk** — a constraint requiring action or review before the later stage.

## Identity and systemd

| Check | Result | Classification |
|---|---|---|
| OS | Oracle Linux Server 9.5, `VERSION_ID=9.5`, `platform:el9`. | Confirmed fact |
| Kernel / architecture | `6.18.58.1-microsoft-standard-WSL2`, `x86_64`; Intel Core i5-8365U, 8 logical CPUs / 4 cores, AVX2. | Confirmed fact; WSL2 indicated by kernel signature |
| Registered WSL distro name | Not printed in the saved output. | Unverified |
| PID 1 | `/sbin/init`, process name `systemd`. | Confirmed fact |
| systemd | Version 252; `systemctl is-system-running` is `running`; `systemd-journald` active. | Confirmed fact |
| WSL per-distro configuration | `/etc/wsl.conf` and `systemd-detect-virt` were not included in this run. | Unverified |
| Session identity | Stage 2 preflight ran as UID 1000 (`alexbashiot`); current cgroup path is `/non-systemd`. | Confirmed from preflight output |

## Cgroups and resources

| Check | Result | Classification / impact |
|---|---|---|
| Cgroup type/mount | cgroup v2 (`cgroup2fs`), mount is `rw`. | Confirmed fact; positive Docker/K3s baseline |
| Root controllers | `cpuset cpu io memory hugetlb pids rdma`. | Confirmed fact |
| Root `cgroup.subtree_control` | `memory pids`. | Confirmed fact; CPU controller is available but not enabled for child cgroups in this snapshot |
| Root cgroup limits | `memory.max=max`, `cpu.max=max 100000`, `pids.max=max`; memory.current about 1.45 GB at snapshot. | Confirmed root-cgroup values, not WSL VM caps |
| Current process cgroup | `/non-systemd`; its `cgroup.controllers` contains only `memory pids`. | Confirmed fact; current shell's cgroup does not expose CPU control |
| systemd resource accounting | Manager defaults are yes for CPU, memory, tasks; `system.slice` and `user.slice` also report `CPUAccounting=yes`, `MemoryAccounting=yes`, `TasksAccounting=yes`. | Confirmed systemd properties; on cgroup v2 `CPUAccounting` is always available and does not enable the `cpu` controller |
| `system.slice` controllers | `cgroup.controllers` and `cgroup.subtree_control` both show only `memory pids`; `cpu.max` is absent. | Confirmed fact; `cpu` is kernel-available but not enabled in the service hierarchy because no CPU control setting currently requests it |
| Container runtime impact | Kubernetes/runtime need cgroups for resource enforcement. K3s's documented startup prerequisite is cgroups; current evidence does not establish that the absent `cpu` controller blocks K3s installation/start. | K3s install is not blocked by this finding alone; pod CPU requests/limits need validation after enabling CPU control through supported systemd resource settings |
| RAM / CPU | 7.7 GiB RAM (6.4 GiB available at sample), 8 CPUs. | Confirmed snapshot; actual host and WSL VM configuration limits not established |
| Swap | `/proc/swaps` lists `/dev/sdc`, 2 GiB, with 0 used. | Confirmed active/configured but idle in this snapshot; check selected Kubernetes version's swap behavior |
| Linux root disk | ext4, 1007 GiB total, 950 GiB available; `/dev/sdd` 1 TiB. | Confirmed filesystem view; WSL VHD maximum/dynamic allocation unknown |
| Windows C: mount | Earlier Stage 1 snapshot: 71 GiB available; direct Stage 2 snapshot (2026-12-06): 62 GiB available. | Confirmed snapshots; **risk** for image mirror and Docker data; order-specific image size unknown |

## Kernel, firewall, and networking

| Check | Result | Classification / impact |
|---|---|---|
| Kernel config | Built-in: `OVERLAY_FS`, `NF_CONNTRACK`, `VETH`, `VXLAN`, cgroups, memory and cpuset. Modules: bridge, bridge netfilter, ip_tables, iptable_nat, tun, NFS client and NFSD. | Confirmed from `/proc/config.gz`; promising container/CNI baseline |
| Loaded modules/filesystems | bridge, br_netfilter, ip_tables, tun, sunrpc loaded. overlay filesystem registered. | Confirmed fact |
| iptables backend | iptables 1.8.10 `(nf_tables)`; `iptables -t nat -S` and `ip6tables -S` succeed. Current tables show ACCEPT policies and no custom entries in those tables. | Confirmed read-only access; no firewall rules changed |
| nft executable | `nft` CLI availability was not printed in this output. | Unverified; iptables-nft works without establishing nft CLI availability |
| Sysctl | `net.ipv4.ip_forward=0`; bridge netfilter IPv4/IPv6 values are `1`; `rp_filter=0`. | Confirmed fact; review forwarding against selected K3s/CNI before installing K3s |
| Network | `eth0` is `172.18.202.179/20`; default route via `172.18.192.1`; local WSL resolver address is `10.255.255.254/32`. | Confirmed network snapshot; exact WSL network mode not identified |
| DNS | `/etc/resolv.conf` contains WSL-generated nameserver `10.255.255.254`; `getent hosts localhost` returns `::1 localhost`. | Resolver config and local hosts lookup confirmed; external DNS not validated |

## Docker, K3s, and utilities

| Check | Result | Classification |
|---|---|---|
| Docker/container runtime/Kubernetes tools | `docker`, `dockerd`, `containerd`, `ctr`, `runc`, `kubectl`, `helm`, and `k3s` not found in PATH. | Confirmed in target output; not installed |
| ESI-listed command inventory | Present: `base64`, `curl`, `cut`, `grep`, `jq`, `sha256sum`, `unzip`; `docker`, `kubectl`, `yq`, and `mirrormgr` absent in the direct 2026-12-06 run. | Target state confirmed; exact requirements from v_076 confirmed; install sources/versions remain to determine |
| SELinux | `getenforce` reports `Disabled`. | Confirmed fact |
| ESI / Docker package sources | The user-supplied v_076 guide confirms the host command list and says Docker manages containers. It does not specify OL 9.5 package names/sources or Docker installation procedure. | Tool requirements confirmed; install sources/versions unverified |

## NFS and RWX

| Check | Result | Classification |
|---|---|---|
| NFS userspace | `nfs-utils` 2.5.4 and `rpcbind` packages present; `mount.nfs`, `rpc.nfsd`, `exportfs`, and `rpcbind` found. | Confirmed fact |
| NFS kernel support | `modinfo` found matching `nfs.ko` and `nfsd.ko`; kernel config has `NFS_FS=m`, `NFSD=m`. Neither module appears in `lsmod` and no NFS mount is listed. | Client/server support compiled and module files present; runtime not tested |
| NFS services | `nfs-server.service` inactive; `rpcbind.service` active. | Confirmed fact; no service was started by the validation |
| RWX server function | No export, mount, RPC, or Kubernetes provisioner test was run. | Unverified; RWX remains open |

## ESI and cluster release requirements

The user supplied the matching ESI guide v_076 as [`docs/espex.pdf`](espex.pdf). It states its work-environment assumptions as RHEL 8 and lists Docker, kubectl, yq and SAS Mirror Manager among the required tools. The own-cluster procedure does not state a Kubernetes version range. General SAS Viya LTS 2026.09 platform notes specify Kubernetes 1.34.x–1.36.x and Contour 1.33.0 or later. Use these as candidate version constraints, but verify their applicability to this ESP ESI standalone topology before pinning/installing. [SAS LTS 2026.09 platform notes](https://documentation.sas.com/api/collections/itopscdc/v_047/docsets/itopswn/content/itopswn.pdf?locale=en)

The ESI guide also confirms changes to Orders API authentication and encryption for sensitive ESI configuration values; follow the matching 2026.09 ESI instructions at the later configuration stage. [SAS ESP What's New — LTS 2026.09](https://documentation.sas.com/api/collections/espcdc/v_016/docsets/espwn/content/espwn.pdf?locale=en)

## Latest target snapshot

The direct 2026-12-06 run of [`scripts/stage2-preflight.sh`](../scripts/stage2-preflight.sh) confirms systemd running, cgroup v2 read-write, 2 GiB idle swap, `net.ipv4.ip_forward=0`, 7.7 GiB RAM, 8 CPUs, 62 GiB Windows C: free, and `mirrormgr`, Docker, kubectl, yq absent. It made no changes or external requests. The existing text file remains the earlier user-saved output; the fresh run was not saved over it.

## State after approved Stage 3 preparation (2026-12-07)

The user approved IPv4 forwarding configuration and Docker Engine installation. Exact command lines and the initial sysctl path issue are recorded in [`docs/stage3-installation-plan.md`](stage3-installation-plan.md).

| Check | Current result | Classification |
|---|---|---|
| IPv4 forwarding | `net.ipv4.ip_forward=1`, persisted in `/etc/sysctl.d/90-k3s.conf`. The directory had to be created because it was absent. | Confirmed applied and verified |
| Docker packages | Docker CE/CLI 29.10.1; Compose 5.8.1; Buildx 0.39.1; Docker `containerd.io` 2.4.2; runc 1.5.3. | Confirmed installed |
| Docker daemon | `docker.service` is enabled and active. `sudo docker version` reached the daemon. | Confirmed |
| Docker socket | Unprivileged `docker version` was denied; access is through sudo. The user accepts root-mediated Docker operations; no Docker group membership was added. | Confirmed; expected privilege boundary |
| Other package changes | `dnf-plugins-core`, `python3-dnf-plugins-core`, and `yum-utils` were upgraded; Docker dependencies installed `container-selinux`, `nftables`, and `jansson`. Docker CE repository was added. | Confirmed from DNF transaction |

At the end of the Stage 3 host-preparation snapshot, K3s, Contour, NFS server, storage provisioner, SAS images, and ESI workflow had not been installed or run. Pod routing and Docker/K3s networking remained unverified until the cluster stage.

## State after K3s installation (2026-12-07)

K3s `v1.36.7+k3s1` is installed and node `espone` is `Ready`. Docker and IPv4 forwarding remain as recorded above. CoreDNS, local-path-provisioner, and metrics-server are `Running`; local-path is the default StorageClass; Traefik is disabled. Contour v1.33.8/Envoy v1.38.9 were installed later under user approval. Their pods and services are healthy, but application routing, WSL/Windows reachability, NFS server behavior, and RWX PVCs remain unverified. See [`docs/k3s-installation.md`](k3s-installation.md) and [`docs/contour-installation-plan.md`](contour-installation-plan.md) for exact commands and results.
