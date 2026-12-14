# NFS RWX preflight and host smoke test

Date: 2026-12-08. The discovery preflight was read-only. The later NFS host configuration and local mount test were performed under separate explicit user approval and are recorded below. No kernel, firewall, Windows/WSL networking, or Kubernetes changes were made.

## Execution context and outcome

The first pass ran in the restricted inspection shell. It reported Oracle Linux Server 9.5 and the WSL kernel identity, but the sandbox blocked systemd bus access, netlink, and localhost RPC. After approval, the blocked read-only checks were rerun without `sudo` outside that sandbox. Those direct checks obtained the service, listener, address/route, RPC, and capacity state below. The attempted Kubernetes read still could not read `/etc/rancher/k3s/k3s.yaml`; no kubeconfig contents were read. The preflight itself changed no files or services; the subsequent approved NFS setup is documented at the end of this report.

## Results

| Check | Result | Classification / limitation |
|---|---|---|
| `/etc/os-release`, `uname -a` | Shell reports Oracle Linux Server 9.5, x86_64, kernel `6.18.58.1-microsoft-standard-WSL2`. | Confirmed in the inspection shell. |
| NFS user-space tools | `nfsstat`, `exportfs`, `showmount`, `mount.nfs`, `rpc.nfsd`, `rpcinfo`, and `modinfo` are present. | Confirmed in this command environment. |
| NFS packages | `nfs-utils-2.5.4-45.0.1.el9.x86_64` and `rpcbind-1.2.6-7.el9_9.1.x86_64` are installed. | Confirmed in this command environment. |
| NFS configuration | `/etc/nfs.conf` is readable. Its `[nfsd]` section has active `rdma=y` and `rdma-port=20049`; protocol and host settings are otherwise commented defaults. `/etc/exports` is empty. `/etc/nfs.conf.d` is absent; `/etc/exports.d` exists and is empty. | Confirmed at original discovery. The initial proposed `rdma=n` override was later found to produce a startup warning on installed OL 9.5 nfs-utils; see the 2026-12-14 finding below. |
| systemd service state | Initial direct check: `nfs-server` was `inactive`/`disabled`; `rpcbind` was `active`/`enabled`. Before setup, `rpc-statd` was `inactive`/`static`, while `rpc-statd-notify` was already `active`/`exited`, `static`, `Result=success`, since system startup; `/usr/sbin/sm-notify` exited successfully. | Confirmed at checks on 2026-12-08. No service state was changed. The completed notify oneshot is pre-existing and will be left untouched. |
| NFS systemd unit definitions | Installed `nfs-server.service` requires `nfs-mountd`, wants `rpcbind.socket`, `rpc-statd`, `rpc-statd-notify`, `nfs-idmapd`, and `nfsdcld`; its stop hook runs `exportfs -au` and `exportfs -f`. `nfs-mountd.service` binds to the NFS server unit. The `rpc-statd.service` description identifies it as an NFSv2/3 monitor. | Unit-file contents confirmed. Stop hook means existing exports must be checked before NFS service start/rollback. |
| Kernel NFS functions | `/proc/config.gz` reports `CONFIG_NFS_FS=m`, `CONFIG_NFSD=m`, `CONFIG_NFS_V4=m`, and `CONFIG_SUNRPC=m`. `modinfo` finds matching NFS client/server modules for the reported kernel. `/proc/modules` shows `sunrpc` loaded, but no `nfs`/`nfsd`; `/proc/filesystems` shows `rpc_pipefs` only. `/proc/fs/nfsd/versions` is absent. | Module support/files are confirmed in this command environment. NFS modules are not shown loaded here; this does not establish target runtime state because proc/kernel views may be sandbox-scoped. NFS server functionality remains unverified. |
| Server/export state | Direct no-sudo checks: `nfsstat -s` reports no server stats (`/proc/net/rpc/nfsd` absent); `/proc/fs/nfsd/versions` is absent; `rpcinfo -p 127.0.0.1` lists only portmapper v2/v3/v4 on TCP/UDP 111. No NFS server is active. The first sandbox-only `exportfs -s` attempt failed to acquire `/var/lib/nfs/.etab.lock` because that shell's filesystem was read-only. | NFS server not active; export table not queried successfully. `/etc/exports` is empty in the inspected configuration. |
| Listeners/network | Direct no-sudo checks show rpcbind TCP/UDP port 111 bound to `0.0.0.0` and `[::]`. The full listener output also showed SSH 22, Flannel VXLAN 8472/UDP, K3s API 6443/TCP, and kubelet 10250/TCP on wildcard addresses. No listener on NFS 2049 or RDMA NFS 20049 appeared. `ip` reports `eth0` as `172.18.202.179/20`, default gateway `172.18.192.1`, K3s CNI `10.42.0.0/24`, and Docker bridge `172.17.0.0/16` down. | Confirmed local socket/address state at check time. This does not establish reachability from Windows, LAN, or the internet. Existing wildcard listeners were not changed. |
| Filesystem/capacity | Direct `df` reports `/` on ext4 `/dev/sdd`, 1007 GiB total, 6.6 GiB used and 950 GiB available. `/srv/nfs/esp-rwx` does not exist; `/srv` exists. | Confirmed capacity snapshot at check time; WSL VHD/Windows host maximum is not measured by this value. |
| Permissions | The user cannot write `/etc/nfs.conf`, `/etc/exports.d`, or `/srv` in this shell. No write was attempted. | Confirmed permission result for this shell only. Any system setup will require a separately approved privileged action. |
| Kubernetes context | `/usr/local/bin/k3s kubectl get node -o wide` cannot read `/etc/rancher/k3s/k3s.yaml` (`permission denied`). | Cluster check not completed; no kubeconfig contents were read. The earlier approved cluster inventory remains the applicable cluster evidence. |

## Commands executed

Identity and platform: `id`; `cat /etc/os-release`; `uname -a`.

Tool/package/config inventory: `command -v` for `nfsstat exportfs showmount mount.nfs rpc.nfsd rpcinfo modinfo systemctl ss findmnt df`; `rpm -q nfs-utils rpcbind`; read-only `sed` of `/etc/nfs.conf`, `/etc/nfs.conf.d/*.conf`, `/etc/exports`, and `/etc/exports.d/*.exports` when present; `ls -la /etc/exports.d /etc/nfs.conf.d`.

Runtime/kernel/storage/network: `systemctl is-active nfs-server rpcbind`; `systemctl is-enabled nfs-server rpcbind`; `sed` of installed `nfs-server.service`, `nfs-mountd.service`, `rpc-statd.service`, `rpcbind.service`, and `rpcbind.socket`; attempted `systemctl is-active/is-enabled nfs-mountd rpc-statd rpc-statd-notify rpcbind.socket` (blocked by sandbox bus restrictions); after approval, `systemctl show/status rpc-statd-notify.service` and `ss -lntup` filtered to 111/2049/20049; `cat /proc/filesystems`; `grep` of `/proc/modules`; `cat /proc/fs/nfsd/versions` if readable; `ss -lntup`; `nfsstat -s`; `exportfs -s`; `modinfo nfsd`, `modinfo nfs`, `modinfo sunrpc`; read-only grep of NFS-related values in `/proc/config.gz`; `rpcinfo -p 127.0.0.1`; `ip -br addr`; `ip route`; `findmnt -T /srv`; `df -hT / /srv "$HOME"`; existence/permissions checks for candidate paths; and `/usr/local/bin/k3s kubectl get node -o wide`.

During the initial read-only preflight, no command invoked `sudo`; blocked systemd/netlink/RPC observations were retried outside the sandbox without `sudo`. During the separately approved setup precondition check, `sudo -n test -s /var/lib/nfs/etab` was used only to read/check the existing export table. No privileged mutation was performed.

## Assessment and next gate

At original preflight time, NFS server support was inactive, `/etc/exports` empty, and there was no NFS listener on 2049 or RDMA listener on 20049. The initial task drop-in used `rdma=n`, which logged `unable to interpret port name n` on the installed package. On 2026-12-14 the active base RDMA keys were unset and the task drop-in was replaced without an RDMA key; the corrected start had no `rpc.nfsd` warning, no RDMA port, and only NFSv4.0 enabled. rpcbind remains active/enabled on wildcard IPv4/IPv6 port 111; it was not changed. The user's non-internet-exposed constraint has not been independently tested; wildcard binds alone do not prove internet reachability.

The user approved leaving the pre-existing rpcbind service/socket untouched. The wildcard K3s API and kubelet listeners remain existing state; this workflow did not modify them. The NFS host setup and all-squash UID/GID 1000 host smoke test passed. NFS CSI v4.13.6 is installed and healthy. The approved test RWX StorageClass/PVC is Bound and two pods passed cross-read checks; SAS-specific claim permissions remain unverified.

## Approved NFS setup precondition check — 2026-12-08

The user approved the proposed NFSv4.0 host configuration and smoke test. The initial checks were run before any mutation. Commands included `id`, `getenforce`, `ls -Zd /srv`, `systemctl show` for the NFS/RPC units, a read-only `sudo -n test -s /var/lib/nfs/etab`, path-existence checks, and `ss` filtered to ports 111/2049/20049. Results: `nfs-server` inactive/disabled; `rpc-statd` inactive/static; `rpc-statd-notify` active/exited/static with `Result=success` and `ExecMainStatus=0` (the `sm-notify` process completed at system startup); `rpcbind` active/enabled; SELinux disabled; export table empty; every proposed config/data/mount path absent; ports 2049 and 20049 absent, rpcbind 111 still wildcard-bound. The active/exited notify unit is not a running daemon and has no listener. No NFS configuration or service was changed. The original proposal to mask that unit was revised to leave it untouched and runtime-mask only the inactive `rpc-statd.service`.

## Approved NFS host setup and smoke test — 2026-12-08

After the user approved the revised service handling, the configuration and test sequence in [the NFS plan](nfs-rwx-plan.md) was executed, with the runtime mask limited to `rpc-statd.service`; the already-completed `rpc-statd-notify.service` was left untouched.

Changes made:

- Created `/etc/nfs.conf.d/esp-lab.conf`: bind NFS to `127.0.0.1`; disable NFSv3, NFSv4.1, NFSv4.2, and RDMA; keep NFSv4.0 enabled.
- Created `/etc/exports.d/esp-lab.exports`: export `/srv/nfs/esp-rwx` only to `127.0.0.1`, read/write, `sync`, `root_squash`, `no_subtree_check`, `fsid=0`.
- Created `/etc/systemd/system/nfs-mountd.service.d/v4only.conf` to run `rpc.mountd --no-tcp --no-udp`.
- Created `/srv/nfs/esp-rwx`, owned by `alexbashiot:alexbashiot`, mode `0770`.
- Runtime-masked the inactive `rpc-statd.service`, reloaded systemd, and started `nfs-server.service` manually. `nfs-server` remains disabled at boot. `rpcbind` was left active/enabled and unchanged.

Validation:

- `nfs-server.service` and `nfs-mountd.service` are active; `nfs-server` is still disabled at boot. `rpc-statd` is inactive and runtime-masked. `rpc-statd-notify` remains active/exited (pre-existing, successful oneshot); rpcbind remains active.
- `sudo -n cat /proc/fs/nfsd/versions` returned `-3 +4 -4.1 -4.2`; the explicit NFSv4.0 client mount below succeeded.
- `sudo -n exportfs -v` showed only `/srv/nfs/esp-rwx` for `127.0.0.1`, with `rw,sync,fsid=0,root_squash`.
- `ss -lntup` showed NFS TCP 2049 only on `127.0.0.1`; no listener on 20049 or new NFSv3 mountd ports. Existing wildcard rpcbind 111, K3s API 6443, and kubelet 10250 listeners remain.
- Mounted `127.0.0.1:/` at `/var/tmp/sas-esp-nfs-client` with `vers=4.0,proto=tcp,hard`. `findmnt` reported `FSTYPE nfs4`, `rw`, `vers=4.0`, `proto=tcp`, `addr=127.0.0.1`. As `alexbashiot`, created/read/removed a disposable file and directory. The mount was unmounted and the now-empty temporary mountpoint removed.

The NFS server/export remain configured. The service was manually active during the 2026-12-08 smoke test and found inactive in the 2026-12-14 preflight. At the end of the host NFS setup on 2026-12-08, no NFS CSI driver or Kubernetes StorageClass/PVC/namespace/pod was installed or created. NFS CSI v4.13.6 and test StorageClass/PVC/namespace/pods were installed later on 2026-12-14. The host test recorded above is not itself proof of Kubernetes RWX; the separate two-pod test results are recorded in the NFS CSI stage plan.

## Approved all-squash change, RDMA correction, and host test — 2026-12-14

The user approved changing the dedicated export to `all_squash,anonuid=1000,anongid=1000` and running a host smoke test. The original attempt chronology below records the failure and rollback before the later successful correction and test. The first preflight confirmed `alexbashiot` UID/GID 1000/1000 and absent backup/mountpoint paths, then found `nfs-server.service` inactive and stopped before mutation. After the user approved startup, read-only checks confirmed the expected export/NFS config files, only the task export file in `/etc/exports.d`, and an empty effective export table while stopped. The inactive `rpc-statd.service` was runtime-masked; NFS was started manually. NFSv4.0 versions were available, the existing root-squashed lab export loaded, and TCP 2049 bound only to loopback. `journalctl` reported `rpc.nfsd: unable to interpret port name n`. `nfs-utils-2.5.4-45.0.1.el9.x86_64` reported effective `rdma=n` and `rdma-port=20049`; the base `/etc/nfs.conf` has active `rdma=y`/`rdma-port=20049`, while the task drop-in sets `rdma=n`. No RDMA listener appeared, but the config is not considered cleanly validated.

The initial attempt was rolled back without changing config or export. After the user approved the RDMA correction, one retry failed before privileged commands because the restricted execution context presented sudo as owned by `nobody`; no state changed in that attempt. The approved correction then ran in the host privilege context. Backups of both NFS config files were made under `/var/tmp`; the two base RDMA keys were unset; the task drop-in without an RDMA setting was installed; and NFS started manually. Both RDMA config keys tested unset, versions were `-3 +4 -4.1 -4.2`, `/proc/fs/nfsd/portlist` showed TCP 2049, the listener was `127.0.0.1:2049`, no 20049 listener existed, and startup journal had no `rpc.nfsd` warning. NFS is active manually and disabled at boot; `rpc-statd` remains inactive and runtime-masked.

The approved all-squash export update was backed up at `/var/tmp/esp-lab.exports.pre-all-squash`, installed, and loaded with `exportfs -ra`. The effective export is only `/srv/nfs/esp-rwx` to `127.0.0.1`, with `all_squash,anonuid=1000,anongid=1000`. An NFSv4.0 host mount test wrote as root and read as `alexbashiot`; it passed. The test mountpoint and test files were removed. CSI was installed later after approval; no RWX test Kubernetes resources were created. Exact commands and rollback are recorded in [the NFS CSI stage plan](nfs-csi-stage-plan.md).

The 2026-12-08 configuration and host smoke-test commands are recorded in [the NFS plan](nfs-rwx-plan.md); the 2026-12-14 start, inspection, and rollback commands are recorded in [the NFS CSI stage plan](nfs-csi-stage-plan.md). In the 2026-12-08 setup, the applied difference from the original proposal was to leave `rpc-statd-notify.service` untouched and mask only `rpc-statd.service`.
