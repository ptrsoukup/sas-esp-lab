# Stage 1 — Target-context validation

Updated: 2026-12-05 from the user-provided [`scripts/stage1-final-check.txt`](../scripts/stage1-final-check.txt). The output is from the normal WSL distro context: PID 1 is systemd, systemctl works, and netlink/iptables calls return data. It does not print the registered distro name. The diagnostic session appears to be UID 0 from its cgroup path; repeat remaining user-session checks as the configured regular user.

No packages, services, OS configuration, WSL state, Docker, K3s, Kubernetes resources, or storage were changed by this review. The previous sandbox-only status is superseded by this target-context output.

## Validation summary

| Area / commands represented in supplied output | Result | Classification and impact |
|---|---|---|
| `cat /etc/os-release; uname -a; uname -m; ps -p 1 ...; systemctl --version; systemctl is-system-running` | Oracle Linux Server 9.5, WSL2 kernel, x86_64; PID 1 systemd; state `running`. | Confirmed target-context result. Registered distro name not printed. |
| `stat -f ... /sys/fs/cgroup; findmnt /sys/fs/cgroup; cat cgroup.controllers cgroup.subtree_control; cat memory.max cpu.max pids.max; cat /proc/self/cgroup`; `systemctl show system.slice user.slice ...` | cgroup2fs mounted rw; root controllers include CPU/memory/etc.; root, `/non-systemd`, and `system.slice` expose only `memory pids` to child scopes. `system.slice` has no `cpu.max`. systemd reports `CPUAccounting=yes` on the manager and both slices. | Confirmed normal controller state: on cgroup v2 `CPUAccounting` has no effect on controller activation. K3s install is not blocked by this alone; configure/verify CPU controller delegation before relying on pod CPU requests/limits. |
| `lsmod; cat /proc/filesystems; modinfo ...; zcat /proc/config.gz ...` | Overlay, conntrack, veth, VXLAN and other required functions are built in or available as modules; bridge and br_netfilter are loaded. `modinfo` errors for built-in features do not mean those features are absent. | Positive kernel baseline for Docker/K3s; runtime container operations not tested. |
| `iptables -V; iptables -t nat -S; ip6tables -S` | iptables 1.8.10, nf_tables backend; read-only table queries succeed. | Positive firewall API baseline; no rules were changed. |
| `sysctl ... net.ipv4.ip_forward ...` | IPv4 forwarding is `0`; bridge netfilter values are `1`. | Confirmed. Check selected K3s/CNI behavior; no sysctl changed. |
| `ip -br addr; ip route; ip rule; cat /etc/resolv.conf; getent hosts localhost` | WSL interface and route shown; generated resolver is `10.255.255.254`; localhost lookup works. | Confirmed local network state. External DNS/registry access was not tested. |
| `rpm -q nfs-utils rpcbind; command -v ...; modinfo nfs nfsd; systemctl status nfs-server rpcbind; findmnt -t nfs,nfs4` | NFS utilities and module files exist; `nfs-server` inactive, rpcbind active, no NFS mounts. | NFS client/server support is plausible; functional server and RWX remain unverified. |
| `lscpu; free -h; cat /proc/swaps; df -hT; lsblk` | 8 CPUs, 7.7 GiB RAM, `/dev/sdc` 2 GiB swap (0 used), 950 GiB available in Linux root; 71 GiB free on mounted Windows C:. | Snapshot confirmed; VHD/host caps and actual order image size remain unknown. Swap is active/configured but idle. |
| `command -v` inventory and `rpm -qa` | Docker, K3s, containerd, runc, kubectl and Helm absent; `yq` absent; most listed ESI utilities present. SELinux disabled. | Confirmed. Exact ESI 2026.09 host requirements and package sources remain to be matched. |

## Cgroup assessment

The refreshed output shows that the CPU controller is kernel-available but not enabled under `system.slice`. This is expected until a CPU resource-control property activates it: on cgroup v2, `CPUAccounting=yes` is a no-op because usage accounting is always available. Kubernetes uses the CPU controller to enforce pod CPU requests/limits. Oracle Linux documents systemd `CPUWeight=`/`systemctl set-property` as the supported resource-control interface. See [systemd resource control](https://www.freedesktop.org/software/systemd/man/252/systemd.resource-control.html), [Oracle Linux 9 cgroup v2 management](https://docs.oracle.com/en/operating-systems/oracle-linux/9/systemd/SystemdMngCgroupsV2.html), and [Kubernetes cgroup v2](https://kubernetes.io/docs/concepts/architecture/cgroups/).

## Gate assessment

- **Oracle Linux 9.5:** user has decided this is the accepted project target.
- **Docker Engine:** systemd, cgroup v2 and iptables-nft are confirmed. Install only if the matching ESI 2026.09 guide requires it; Docker and K3s are not presumed incompatible.
- **K3s with bundled containerd:** the missing CPU controller alone is not an installation blocker. K3s documents cgroups as a startup requirement, and cgroup v2 is mounted. Enable/verify CPU delegation before workloads that rely on pod CPU requests/limits. Also review active swap and IPv4 forwarding against the selected K3s/CNI.
- **RWX:** NFS kernel modules and userspace exist; server is inactive and no functional export/PVC test has occurred. Keep RWX as an open storage gate.
- **Capacity:** 71 GiB free on the Windows C: mount is a material image-mirroring constraint; compare against the software order before any downloads.

No Stage 2 OS mutation has been authorized. The user approved Stage 2 preparation only. Any later package/service/sysctl action requires a separate approval with exact commands, expected changes, risks, and rollback.
