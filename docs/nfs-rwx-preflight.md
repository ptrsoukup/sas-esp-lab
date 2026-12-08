# NFS RWX read-only preflight

Date: 2026-12-08. Scope: read-only discovery only. No `sudo`, file writes, service starts, mounts, network changes, or Kubernetes changes were performed.

## Execution context and outcome

The first pass ran in the restricted inspection shell. It reported Oracle Linux Server 9.5 and the WSL kernel identity, but the sandbox blocked systemd bus access, netlink, and localhost RPC. After approval, the blocked read-only checks were rerun without `sudo` outside that sandbox. Those direct checks obtained the service, listener, address/route, RPC, and capacity state below. The attempted Kubernetes read still could not read `/etc/rancher/k3s/k3s.yaml`; no kubeconfig contents were read. No files or services were changed.

## Results

| Check | Result | Classification / limitation |
|---|---|---|
| `/etc/os-release`, `uname -a` | Shell reports Oracle Linux Server 9.5, x86_64, kernel `6.18.58.1-microsoft-standard-WSL2`. | Confirmed in the inspection shell. |
| NFS user-space tools | `nfsstat`, `exportfs`, `showmount`, `mount.nfs`, `rpc.nfsd`, `rpcinfo`, and `modinfo` are present. | Confirmed in this command environment. |
| NFS packages | `nfs-utils-2.5.4-45.0.1.el9.x86_64` and `rpcbind-1.2.6-7.el9_9.1.x86_64` are installed. | Confirmed in this command environment. |
| NFS configuration | `/etc/nfs.conf` is readable. Its `[nfsd]` section has active `rdma=y` and `rdma-port=20049`; protocol and host settings are otherwise commented defaults. `/etc/exports` is empty. `/etc/nfs.conf.d` is absent; `/etc/exports.d` exists and is empty. | Confirmed file contents. Explicit `rdma=n` is required in any approved test configuration. |
| systemd service state | Direct no-sudo check: `nfs-server` is `inactive` and `disabled`; `rpcbind` is `active` and `enabled`. | Confirmed at check time. Existing rpcbind state was not changed. |
| NFS systemd unit definitions | Installed `nfs-server.service` requires `nfs-mountd`, wants `rpcbind.socket`, `rpc-statd`, `rpc-statd-notify`, `nfs-idmapd`, and `nfsdcld`; its stop hook runs `exportfs -au` and `exportfs -f`. `nfs-mountd.service` binds to the NFS server unit. The `rpc-statd.service` description identifies it as an NFSv2/3 monitor. | Unit-file contents confirmed. Current mountd/statd unit runtime states were not obtained because the sandbox blocked the systemd bus. Stop hook means existing exports must be checked before NFS service start/rollback. |
| Kernel NFS functions | `/proc/config.gz` reports `CONFIG_NFS_FS=m`, `CONFIG_NFSD=m`, `CONFIG_NFS_V4=m`, and `CONFIG_SUNRPC=m`. `modinfo` finds matching NFS client/server modules for the reported kernel. `/proc/modules` shows `sunrpc` loaded, but no `nfs`/`nfsd`; `/proc/filesystems` shows `rpc_pipefs` only. `/proc/fs/nfsd/versions` is absent. | Module support/files are confirmed in this command environment. NFS modules are not shown loaded here; this does not establish target runtime state because proc/kernel views may be sandbox-scoped. NFS server functionality remains unverified. |
| Server/export state | Direct no-sudo checks: `nfsstat -s` reports no server stats (`/proc/net/rpc/nfsd` absent); `/proc/fs/nfsd/versions` is absent; `rpcinfo -p 127.0.0.1` lists only portmapper v2/v3/v4 on TCP/UDP 111. No NFS server is active. The first sandbox-only `exportfs -s` attempt failed to acquire `/var/lib/nfs/.etab.lock` because that shell's filesystem was read-only. | NFS server not active; export table not queried successfully. `/etc/exports` is empty in the inspected configuration. |
| Listeners/network | Direct no-sudo checks show rpcbind TCP/UDP port 111 bound to `0.0.0.0` and `[::]`. The full listener output also showed SSH 22, Flannel VXLAN 8472/UDP, K3s API 6443/TCP, and kubelet 10250/TCP on wildcard addresses. No listener on NFS 2049 or RDMA NFS 20049 appeared. `ip` reports `eth0` as `172.18.202.179/20`, default gateway `172.18.192.1`, K3s CNI `10.42.0.0/24`, and Docker bridge `172.17.0.0/16` down. | Confirmed local socket/address state at check time. This does not establish reachability from Windows, LAN, or the internet. Existing wildcard listeners were not changed. |
| Filesystem/capacity | Direct `df` reports `/` on ext4 `/dev/sdd`, 1007 GiB total, 6.6 GiB used and 950 GiB available. `/srv/nfs/esp-rwx` does not exist; `/srv` exists. | Confirmed capacity snapshot at check time; WSL VHD/Windows host maximum is not measured by this value. |
| Permissions | The user cannot write `/etc/nfs.conf`, `/etc/exports.d`, or `/srv` in this shell. No write was attempted. | Confirmed permission result for this shell only. Any system setup will require a separately approved privileged action. |
| Kubernetes context | `/usr/local/bin/k3s kubectl get node -o wide` cannot read `/etc/rancher/k3s/k3s.yaml` (`permission denied`). | Cluster check not completed; no kubeconfig contents were read. The earlier approved cluster inventory remains the applicable cluster evidence. |

## Commands executed

Identity and platform: `id`; `cat /etc/os-release`; `uname -a`.

Tool/package/config inventory: `command -v` for `nfsstat exportfs showmount mount.nfs rpc.nfsd rpcinfo modinfo systemctl ss findmnt df`; `rpm -q nfs-utils rpcbind`; read-only `sed` of `/etc/nfs.conf`, `/etc/nfs.conf.d/*.conf`, `/etc/exports`, and `/etc/exports.d/*.exports` when present; `ls -la /etc/exports.d /etc/nfs.conf.d`.

Runtime/kernel/storage/network: `systemctl is-active nfs-server rpcbind`; `systemctl is-enabled nfs-server rpcbind`; `sed` of installed `nfs-server.service`, `nfs-mountd.service`, `rpc-statd.service`, `rpcbind.service`, and `rpcbind.socket`; attempted `systemctl is-active/is-enabled nfs-mountd rpc-statd rpc-statd-notify rpcbind.socket` (blocked by sandbox bus restrictions); `cat /proc/filesystems`; `grep` of `/proc/modules`; `cat /proc/fs/nfsd/versions` if readable; `ss -lntup`; `nfsstat -s`; `exportfs -s`; `modinfo nfsd`, `modinfo nfs`, `modinfo sunrpc`; read-only grep of NFS-related values in `/proc/config.gz`; `rpcinfo -p 127.0.0.1`; `ip -br addr`; `ip route`; `findmnt -T /srv`; `df -hT / /srv "$HOME"`; existence/permissions checks for candidate paths; and `/usr/local/bin/k3s kubectl get node -o wide`.

No command invoked `sudo`. The blocked systemd/netlink/RPC observations were retried outside the sandbox with the approved non-sudo command invocation; checks requiring root were not run as root.

## Assessment and next gate

The read-only preflight confirms that NFS server support is not active, `/etc/exports` is empty, and no NFS listener on port 2049 or RDMA NFS listener on 20049 was observed. The active NFS config has `rdma=y`, so any later test config must explicitly override it to `rdma=n`. The current NFS service gate is **not ready for configuration** until the pre-existing rpcbind state is addressed in the plan: rpcbind is active/enabled and listens on all IPv4/IPv6 addresses on port 111. NFSv4-only does not normally need rpcbind, but do not assume this existing listener is harmless or alter it without a separate approved plan. The user's non-internet-exposed constraint has not been independently tested; wildcard binds alone do not prove internet reachability.

Before the later NFS configuration/service approval, decide whether to leave pre-existing rpcbind untouched (and document it as existing background service), or include a separately reviewed rpcbind bind-address/service change. Also review the existing wildcard K3s API and kubelet listeners against the test-only/no-service intent. This preflight made no changes. CSI installation and test PVC/pod creation remain separate approval gates.
