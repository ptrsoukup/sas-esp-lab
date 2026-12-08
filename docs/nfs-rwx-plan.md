# NFS RWX storage plan for the SAS ESP lab

Status: proposed implementation plan only. No NFS configuration, service, Kubernetes resource, or WSL kernel has been changed. The user has specified that the WSL kernel must not be changed, and that this is a test-only environment that is neither internet-exposed nor intended to provide services.

## Decision and scope

Use the existing Oracle Linux WSL2 distribution as a temporary NFS server, backed by a dedicated directory on its Linux filesystem. K3s remains on its bundled containerd. Use the upstream Kubernetes NFS CSI driver to provision per-PVC subdirectories and expose an RWX StorageClass to ESI. Keep `local-path` as the RWO candidate.

Proposed NFS safety constraints:

- Offer NFSv4.0 only; disable NFSv3, NFSv4.1, and NFSv4.2 for this test.
- Bind the NFS service to `127.0.0.1` and export only the dedicated lab share to the loopback client.
- Explicitly disable NFS over RDMA (`rdma=n`): the current `/etc/nfs.conf` contains active `rdma=y`, even though no RDMA NFS listener is present while the NFS server is stopped.
- Do not add a Windows port proxy, host mapping, firewall rule, or WSL/global configuration.
- Start the NFS service manually for the test; do not enable it at boot.
- Before and after startup, inspect listening addresses and protocol versions. Require the new NFS TCP listener on 2049 to be loopback-only and no RDMA listener on 20049. The existing rpcbind listener on port 111 is already bound to all IPv4/IPv6 addresses; leave it unchanged for this plan, do not describe the whole host as loopback-only, and decide separately if its existing exposure must be addressed. NFSv4-only does not normally need rpcbind.
- Do not change the WSL kernel. The risk from the reported NFSv4.1/4.2 kernel issue is mitigated by disabling those protocol versions, not claimed fixed. This is a risk-reduction measure for an isolated test, not a substitute for a patched kernel in a service or production environment.

NFSv4.0 loopback client behavior from host-networked CSI pods is a hypothesis to validate. The upstream NFS CSI node DaemonSet uses `hostNetwork: true`; this should allow it to use the node's loopback interface, but the exact K3s/WSL path must be proven in the test. The CSI driver is privileged and requires `SYS_ADMIN` for mounts, which is an explicit security cost of this design.

## Current evidence

- **Confirmed, from the approved 2026-12-08 target inventory:** K3s node `espone` is Ready; it uses K3s containerd. The cluster has only the default `local-path` StorageClass and no PVs/PVCs or RWX StorageClass.
- **Confirmed, from earlier target discovery:** NFS utilities and an `nfsd` module file are present; `nfs-server.service` was inactive. This does not prove that the server starts or can bind/mount under this WSL kernel.
- **Confirmed, from this preflight's configuration read:** `/etc/nfs.conf` has active `rdma=y`; it must be overridden to `rdma=n` for the proposed test. No NFS/RDMA listener was observed while the server was stopped.
- **Confirmed, from this preflight's direct no-sudo runtime checks:** `nfs-server` is inactive/disabled; `rpcbind` is active/enabled and TCP/UDP 111 binds to wildcard IPv4 and IPv6. No listener on NFS 2049 or RDMA NFS 20049 was observed. This rpcbind state predates the proposed NFS test and this plan does not change it.
- **Confirmed, from the current K3s inventory:** the target kernel reports `6.18.58.1-microsoft-standard-WSL2`.
- **External security finding:** CVE-2026-99362 concerns the Linux NFS server's NFSv4.1/4.2 session path. The kernel CVE notice lists fixes across maintained upstream branches; this plan does not assert whether Microsoft's exact WSL build has a backport. The project's mitigation is to disable affected protocol versions and keep the server loopback-only. Verify the actual protocol state after service start.
- **Unverified:** NFSv4.0 server startup, loopback binding, NFSv4 pseudo-root export, pod-to-loopback reachability, CSI provisioning, multi-pod RWX behavior, permissions, and persistence.
- **User decision:** do not update the WSL kernel; environment is for a non-internet-exposed test and will not provide services.

## Proposed versions and Kubernetes objects

- Pin Kubernetes SIG Storage NFS CSI to `v4.13.6` for the first implementation review. Recheck the release and its Kubernetes compatibility before installation; this pin is a planning choice, not installed state.
- Proposed StorageClass name: `nfs-rwx`.
- Provisioner: `nfs.csi.k8s.io`.
- NFS endpoint: `127.0.0.1`; NFSv4.0 pseudo-root share: `/` if the dedicated exported directory is configured as the NFSv4 pseudo-root (`fsid=0`). Confirm this exact server/share combination with a manual client mount before applying the StorageClass.
- Set the mount protocol explicitly to `nfsvers=4.0`; do not copy the upstream sample's `nfsvers=4.1` option.
- Prefer `reclaimPolicy: Retain` and driver `onDelete: retain` so removing a test claim does not silently discard its data. Verify the pinned driver's parameter behavior before applying.
- Do not claim that a requested PVC capacity enforces a quota. NFS CSI directory provisioning does not by itself establish a hard filesystem quota.

## Permissions decision gate

Do not invent SAS UID/GID values. Before finalizing export and StorageClass permissions, inspect the exact ESI-generated PVC/workload configuration and determine the container UID/GID or `fsGroup` behavior. The CSI controller must create directories and SAS pods must write to them.

For a disposable smoke test only, a broad writable mode may be considered after explicit approval and with a clearly named test-only directory/claim. The upstream driver warns that world-writable permissions are unsuitable for production or multi-tenant use. Prefer a scoped ownership/group arrangement if the actual SAS identity is known and validated. Keep `root_squash` unless a specific requirement demonstrates that it prevents provisioning; any change to root mapping needs its own review.

## Staged implementation and validation plan

Each stage below is a separate approval gate. Do not execute it as part of this document preparation.

### A. Read-only preflight

1. Recheck `nfs.conf` parsing support, export tooling, NFS module/config state including the active `rdma=y` setting, `nfs-server` and existing `rpcbind` status, filesystem free space, and current listeners.
2. Record current NFS-related service state and listener addresses so rollback can restore the prior state.
3. Check that the selected Linux filesystem path is not under `/mnt/c` or another Windows-mounted filesystem.
4. Confirm `helm` availability if a Helm-based pinned deployment is proposed; otherwise review the exact versioned CSI manifests locally. Do not use an unpinned remote `curl | sh` workflow.

### B. Prepare a distro-local NFS configuration

Under a later approved sudo change, add only task-specific files, proposed paths:

- `/etc/nfs.conf.d/esp-lab.conf`
- `/etc/exports.d/esp-lab.exports`
- dedicated data root such as `/srv/nfs/esp-rwx`

The candidate NFS daemon settings are (leave `vers4` commented; the RHEL 9 v4-only procedure warns against setting it when selecting specific minor versions):

```ini
[nfsd]
host=127.0.0.1
vers3=n
vers4.0=y
vers4.1=n
vers4.2=n
rdma=n
```

These are proposed settings only. Validate that the installed Oracle Linux `nfs-utils` version accepts them and confirm the effective state in `/proc/fs/nfsd/versions` after starting the service. Configuration-file syntax alone is not proof that the daemon honored the settings.

Export only the dedicated share to the loopback client, use a v4 pseudo-root only if the tested mount path needs it, and keep `root_squash`. Final export options and directory ownership depend on the permissions gate above. Do not export the whole filesystem or a Windows-mounted path.

The installed `nfs-server.service` wants `rpc-statd.service`, `rpc-statd-notify.service`, and `rpcbind.socket`; `rpc-statd` is described by the installed unit as an NFSv2/3 status monitor. At the approved setup attempt, `rpc-statd` was inactive/static. `rpc-statd-notify` was already `active (exited)` with `Result=success`; its `sm-notify` process had completed and no listener was associated with it. Leave this pre-existing completed oneshot untouched. The revised proposal applies a runtime-only mask only to inactive `rpc-statd` for the test session and removes that mask during rollback. The existing rpcbind service/socket will remain untouched. Add the documented v4-only `nfs-mountd.service` drop-in so rpc.mountd starts with `--no-tcp --no-udp`; this daemon remains available locally to set up exports but does not listen for NFSv3 mount requests. Validate this behavior by inspecting all listeners after startup.

Start `nfs-server` only for an approved test session; do not enable it. NFSv4 clients do not normally need rpcbind, but this plan leaves the pre-existing rpcbind service/socket unchanged because it is already active and bound to all addresses. The WSL private-network reachability of that existing listener was not tested.

### C. Validate local NFS before Kubernetes

1. Confirm only NFSv4.0 is enabled, NFS/RDMA is disabled, the new NFS TCP listener on 2049 is loopback-only, and no listener appears on 20049. Record that pre-existing rpcbind is wildcard-bound on port 111; this plan leaves it unchanged because the proposed NFSv4-only client/server path does not normally use rpcbind. If the requirement is that no RPC listener be reachable on the WSL interface, stop and prepare a separately approved rpcbind change.
2. Mount the exported share from the WSL host using NFSv4.0 and verify create/read/delete operations in a disposable subdirectory.
3. Unmount the test mount and confirm server logs and export state. These operations need root privileges and a separate approval.

Passing this stage validates host NFS only; it does not prove Kubernetes RWX.

### Proposed exact commands for B/C — approval required

The following is the proposed host-only NFS setup and smoke test. Run only after explicit approval. Stop before any mutation if a path already exists, `nfs-server` is not inactive/disabled, `rpc-statd` is active/already masked, or an existing export is found. The commands do not install packages, enable services, modify the firewall, change the WSL kernel/network, or touch Kubernetes.

**Preconditions and baseline** (read-only):

```bash
id
getenforce
ls -Zd /srv
systemctl show nfs-server.service rpc-statd.service rpc-statd-notify.service rpcbind.service -p ActiveState -p SubState -p Result -p UnitFileState
sudo -n test ! -s /var/lib/nfs/etab
test ! -e /etc/nfs.conf.d/esp-lab.conf
test ! -e /etc/exports.d/esp-lab.exports
test ! -e /etc/systemd/system/nfs-mountd.service.d/v4only.conf
test ! -e /srv/nfs/esp-rwx
test ! -e /var/tmp/sas-esp-nfs-client
```

Expected: current facts in [the preflight](nfs-rwx-preflight.md), record SELinux mode and `/srv` label, `rpc-statd` inactive and not already masked, and `rpc-statd-notify` active/exited with successful result (pre-existing, left unchanged); no entries in `/var/lib/nfs/etab`, and all task-specific paths absent. If SELinux is enforcing, review whether the planned export directory label is allowed before creating it; do not change SELinux mode, booleans, or labels in this step. Any other unexpected state aborts pending review. Use `sudo -n` only for commands below that need root.

**Create only task-specific configuration and data path:**

```bash
sudo -n install -d -o root -g root -m 0755 /etc/nfs.conf.d
sudo -n install -d -o root -g root -m 0755 /etc/systemd/system/nfs-mountd.service.d
sudo -n install -d -o alexbashiot -g alexbashiot -m 0770 /srv/nfs/esp-rwx
sudo -n tee /etc/nfs.conf.d/esp-lab.conf >/dev/null <<'EOF'
[nfsd]
host=127.0.0.1
vers3=n
vers4.0=y
vers4.1=n
vers4.2=n
rdma=n
EOF
sudo -n chmod 0644 /etc/nfs.conf.d/esp-lab.conf
sudo -n tee /etc/exports.d/esp-lab.exports >/dev/null <<'EOF'
/srv/nfs/esp-rwx 127.0.0.1(rw,sync,root_squash,no_subtree_check,fsid=0)
EOF
sudo -n chmod 0644 /etc/exports.d/esp-lab.exports
sudo -n tee /etc/systemd/system/nfs-mountd.service.d/v4only.conf >/dev/null <<'EOF'
[Service]
ExecStart=
ExecStart=/usr/sbin/rpc.mountd --no-tcp --no-udp
EOF
sudo -n chmod 0644 /etc/systemd/system/nfs-mountd.service.d/v4only.conf
sudo -n systemctl mask --runtime rpc-statd.service
sudo -n systemctl daemon-reload
sudo -n systemctl start nfs-server.service
```

The export root is owned by the invoking test account (UID/GID 1000 in the recorded target) with mode `0770`; `root_squash` remains enabled. This permits the host user's smoke test while avoiding an invented SAS UID/GID. It does not yet solve permissions for the CSI controller or SAS workloads.

**Verify service, protocol, and listeners before mounting:**

```bash
systemctl show nfs-server.service nfs-mountd.service rpc-statd.service rpc-statd-notify.service rpcbind.service -p ActiveState -p SubState -p Result -p UnitFileState
systemctl is-enabled nfs-server.service
cat /proc/fs/nfsd/versions
sudo -n exportfs -v
ss -lntup
```

Expected: server and mountd active, rpc-statd inactive, rpc-statd-notify remains active/exited with no process/listener, nfs-server still disabled; NFS versions show v3 off, v4.0 on, v4.1/v4.2 off; the share is exported only to `127.0.0.1`; TCP 2049 is bound only to loopback; no listener on 20049 or new NFSv3 mountd ports. Existing wildcard rpcbind port 111 and existing K3s listeners are expected baseline. If effective protocol/binds differ, do not mount; stop the service and roll back.

**Host NFSv4.0 smoke test:**

```bash
sudo -n install -d -o alexbashiot -g alexbashiot -m 0750 /var/tmp/sas-esp-nfs-client
sudo -n mount -t nfs -o vers=4.0,proto=tcp,hard 127.0.0.1:/ /var/tmp/sas-esp-nfs-client
findmnt --target /var/tmp/sas-esp-nfs-client -o SOURCE,FSTYPE,OPTIONS
mkdir /var/tmp/sas-esp-nfs-client/.esp-rwx-host-smoke
printf '%s\n' 'NFSv4.0 host smoke test' > /var/tmp/sas-esp-nfs-client/.esp-rwx-host-smoke/result.txt
test "$(cat /var/tmp/sas-esp-nfs-client/.esp-rwx-host-smoke/result.txt)" = 'NFSv4.0 host smoke test'
rm /var/tmp/sas-esp-nfs-client/.esp-rwx-host-smoke/result.txt
rmdir /var/tmp/sas-esp-nfs-client/.esp-rwx-host-smoke
sudo -n umount /var/tmp/sas-esp-nfs-client
```

This verifies only a local host mount and write. It does not install CSI or prove RWX from Kubernetes pods.

**Rollback if stopping the test:**

```bash
if mountpoint -q /var/tmp/sas-esp-nfs-client; then sudo -n umount /var/tmp/sas-esp-nfs-client; fi
sudo -n systemctl stop nfs-server.service
sudo -n rm -f /etc/nfs.conf.d/esp-lab.conf /etc/exports.d/esp-lab.exports /etc/systemd/system/nfs-mountd.service.d/v4only.conf
sudo -n systemctl daemon-reload
sudo -n systemctl unmask --runtime rpc-statd.service
sudo -n rmdir /etc/nfs.conf.d /etc/systemd/system/nfs-mountd.service.d /var/tmp/sas-esp-nfs-client
```

Run the rollback only for this task's files and units. `systemctl stop nfs-server` runs `exportfs -au`, so the precondition that the original export table is empty is required. `rmdir` removes only empty directories and fails safely otherwise. Preserve `/srv/nfs/esp-rwx` and `/srv/nfs` with any data for review. The smoke-test file and directory are removed by the test commands. Do not stop rpcbind, disable any service, or use `exportfs -ua` directly.

The `nfs-mountd` drop-in follows the RHEL 9 v4-only procedure; verify its effect on the installed OL 9.5 units through the listener check. Oracle Linux documentation confirms NFSv4 does not need rpcbind on the wire and that nfs-mountd is still used locally to set up exports. See [RHEL 9 NFSv4-only guidance](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/configuring_and_using_network_file_services/deploying-an-nfs-server_configuring-and-using-network-file-services#configuring-an-nfsv4-only-server_deploying-an-nfs-server) and [Oracle Linux 9 NFS services](https://docs.oracle.com/en/operating-systems/oracle-linux/9/nfs/about-nfs-services_concept.html).

### D. Install the pinned NFS CSI driver

1. Review exact v4.13.6 manifests/chart, images, privileged containers, host networking, RBAC, and image sources before applying anything.
2. Request separate approval for downloading CSI images and installing the provisioner in `kube-system`.
3. After approval, verify CSI controller and node pods become Ready and inspect events/logs without printing credentials.
4. Verify the CSI node pod can reach the loopback NFS endpoint using the planned NFSv4.0 mount options.

### E. Create and test RWX

1. Apply the reviewed `nfs-rwx` StorageClass and create a disposable RWX claim in a test namespace.
2. Mount the claim from two separate pods concurrently. Write distinct records from each pod, read both records from both pods, and test simultaneous appends.
3. Test the actual non-root identity/`fsGroup` required by ESP once known; record ownership and mode results.
4. Restart/recreate a test pod and confirm data persistence. Confirm reclaim behavior while retaining the claim/PV and data unless cleanup receives separate approval.
5. Only after these checks pass, compare the StorageClass and permission behavior against the ESI-generated claims and allow ESI preparation to continue.

## Risks and limitations

| Finding | Classification | Impact / mitigation |
|---|---|---|
| NFS server is not yet configured or tested in WSL | Unverified | It may fail to start or mount; test host NFS before adding CSI. |
| Existing NFS configuration sets `rdma=y` | Confirmed in preflight | Explicitly override with `rdma=n` before starting NFS; verify no port 20049 listener. |
| Exact WSL kernel CVE backport status is unknown | Unverified | Disable NFSv4.1/4.2 and bind loopback-only for this isolated test; do not present this as a kernel fix or production security posture. |
| CSI uses host networking and a privileged mount container | Confirmed in pinned upstream manifest | Broadens the cluster component's host access; review pinned manifests and keep the cluster single-user/test-only. |
| Loopback reachability from host-network CSI pods | Assumption | Validate with a disposable claim before ESI. |
| Existing rpcbind wildcard listener | Confirmed | TCP/UDP 111 already bind to wildcard IPv4/IPv6 while `nfs-server` is inactive. This plan leaves it unchanged; it does not claim all RPC services are loopback-only. Decide separately whether the existing listener is acceptable in the test environment. |
| SAS storage ownership/permissions | Unverified | Resolve from ESI-generated configuration; do not guess UID/GID. |
| Test-only environment is not internet-exposed | User-stated constraint | Keep Windows/WSL networking untouched; this does not remove local or kernel risk. |
| NFS capacity request is not a hard quota | Driver limitation to verify for pinned version | Treat requested capacity as scheduling/accounting unless a separately validated quota mechanism is configured. |
| Data retention | Risk | Retain reclaim policy and avoid cleanup until data is reviewed. |

## Approval-ready actions for the next stage

The original B/C approval was paused because `rpc-statd-notify.service` was active/exited rather than inactive. The revised proposal leaves this completed, pre-existing oneshot untouched and runtime-masks only the inactive `rpc-statd.service`; the user has already approved leaving rpcbind unchanged. Obtain approval for this revised service-mask scope before making changes. D/E (image downloads, privileged CSI pods, Kubernetes objects/PVCs) remain separate approval gates.

Before executing B/C, recheck the preconditions and use the exact commands above. Risks and rollback are documented there: rollback removes only task-specific files, stops the NFS service started for this test, preserves the data directory, and restores the runtime mask state. Do not use `exportfs -ua` manually because it unexports unrelated shares. Do not uninstall CSI or delete Kubernetes resources as part of rollback without a separate approval.

## References

- [Linux CVE-2026-99362 announcement](https://lists.openwall.net/linux-cve-announce/2026/11/19/36)
- [Red Hat CVE-2026-99362 advisory](https://access.redhat.com/security/cve/cve-2026-99362)
- [NFS CSI driver v4.13.6 release](https://github.com/kubernetes-csi/csi-driver-nfs/releases/tag/v4.13.6)
- [NFS CSI v4.13.6 node DaemonSet](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/deploy/csi-nfs-node.yaml) — `hostNetwork`, privileged NFS mount container and `SYS_ADMIN` capability
- [NFS CSI v4.13.6 driver parameters](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/docs/driver-parameters.md)
- [nfs.conf(5)](https://www.man7.org/linux/man-pages/man5/nfs.conf.5.html)
- [rpc.nfsd(8)](https://www.man7.org/linux/man-pages/man8/nfsd.8.html)
- [Oracle Linux 9 NFS server documentation](https://docs.oracle.com/en/operating-systems/oracle-linux/9/nfs/configuring-nfs-server.html)
