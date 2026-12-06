# System discovery — target-context results

Updated: 2026-12-05 from the user-provided output in [`scripts/stage1-final-check.txt`](../scripts/stage1-final-check.txt). The target product release is SAS ESP LTS 2026.09. No packages, services, OS configuration, Kubernetes resources, SAS images, or ESI workflows were changed or started during this discovery.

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
| Windows C: mount | 9p, 476 GiB total, 71 GiB available. | Confirmed snapshot; **risk** for image mirror and Docker data; order-specific image size unknown |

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
| ESI-listed command inventory | Present: `curl`, `jq`, `unzip`, `tar`, `sha256sum`, `base64`, `grep`, `cut`; `yq` absent. | Confirmed target output; exact 2026.09 guide must confirm authoritative requirements/source |
| SELinux | `getenforce` reports `Disabled`. | Confirmed fact |
| ESI / Docker package list | SAS LTS 2026.09 release note was found, but the exact matching host prerequisite checklist/order guide was not retrieved in this pass. | Unverified; do not infer package names or sources |

## NFS and RWX

| Check | Result | Classification |
|---|---|---|
| NFS userspace | `nfs-utils` 2.5.4 and `rpcbind` packages present; `mount.nfs`, `rpc.nfsd`, `exportfs`, and `rpcbind` found. | Confirmed fact |
| NFS kernel support | `modinfo` found matching `nfs.ko` and `nfsd.ko`; kernel config has `NFS_FS=m`, `NFSD=m`. Neither module appears in `lsmod` and no NFS mount is listed. | Client/server support compiled and module files present; runtime not tested |
| NFS services | `nfs-server.service` inactive; `rpcbind.service` active. | Confirmed fact; no service was started by the validation |
| RWX server function | No export, mount, RPC, or Kubernetes provisioner test was run. | Unverified; RWX remains open |

## ESI release note

SAS's LTS 2026.09 release notes state that ESI can deploy all supported ESP releases and specify using the latest ESI container image for updates. They also announce changes to Orders API authentication and encryption for sensitive ESI configuration values; these must be handled using the matching 2026.09 ESI instructions at the later configuration stage. [SAS ESP What's New — LTS 2026.09](https://documentation.sas.com/api/collections/espcdc/v_016/docsets/espwn/content/espwn.pdf?locale=en)

The ESI host checklist from the older public v_058 guide is not treated as authoritative for package installation for the 2026.09 target. No OS packages are proposed until the matching guide/order materials are available.

## Next read-only checks

Run [`scripts/stage2-preflight.sh`](../scripts/stage2-preflight.sh) from the configured non-root shell in the target distro. It reports cgroup controllers at the current process and its ancestors, `/proc/swaps`, and tool inventory without making changes or contacting external hosts.
