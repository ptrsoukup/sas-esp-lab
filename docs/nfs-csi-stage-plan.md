# NFS CSI installation and RWX test plan

Status: NFS RDMA correction and all-squash host test completed on 2026-12-14. NFS CSI `v4.13.6` is installed and healthy. The approved RWX Kubernetes test also completed: namespace, StorageClass, PVC/PV, and two test pods are present; both pods read each other's files. Keep these test resources and data until a separately approved cleanup plan.

## Decision

Use the Kubernetes SIG Storage NFS CSI driver `v4.13.6`, pinned to the reviewed release. Use the versioned static manifests with the upstream local install script, not an unpinned `curl | bash` command. The existing preflight recorded that Helm is not installed, so this plan does not add Helm.

The upstream release notes identify `v4.13.6` as GA for Kubernetes 1.21+ and show a verified signed release commit. The current lab K3s version is in the supported range. This is upstream compatibility only; it is not SAS certification of NFS CSI, Oracle Linux WSL, or this topology. [Release v4.13.6](https://github.com/kubernetes-csi/csi-driver-nfs/releases/tag/v4.13.6), [upstream compatibility table](https://pkg.go.dev/github.com/kubernetes-csi/csi-driver-nfs)

## Manifest and image review

The pinned installer applies four versioned files: RBAC, the `CSIDriver` object, the controller Deployment, and the node DaemonSet. It does not install the optional snapshot CRDs/controller unless invoked with the `snapshot` option. The regular controller manifest still includes the `csi-snapshotter` sidecar, although the optional snapshot API resources are not installed. Snapshot functionality is outside this test.

The manifests create cluster-wide `ClusterRole`, `ClusterRoleBinding`, and `CSIDriver` objects, service accounts in `kube-system`, one controller Deployment, and one node DaemonSet. The provisioner role can create, patch, and delete PVs and update PVCs. The resizer role can update PV/PVC status. This is broad cluster-level authority.

Both controller and node pods use `hostNetwork: true`; the controller needs host networking to mount NFS during provisioning. Both run the NFS plugin privileged with `SYS_ADMIN` and privilege escalation. The node plugin mounts `/var/lib/kubelet/pods` using bidirectional mount propagation. These permissions let the driver mount network filesystems into workloads, and materially increase the impact of a compromised driver. The node DaemonSet tolerates all taints. Keep this single-user, test-only cluster.

Images in the reviewed v4.13.6 manifests:

| Image | Purpose |
|---|---|
| `registry.k8s.io/sig-storage/nfsplugin:v4.13.6` | NFS CSI controller and node plugin |
| `registry.k8s.io/sig-storage/csi-provisioner:v6.3.0` | Dynamic PV creation |
| `registry.k8s.io/sig-storage/csi-resizer:v2.2.1` | PVC resize controller |
| `registry.k8s.io/sig-storage/csi-snapshotter:v8.6.0` | Snapshot sidecar (snapshot API installation is not in this stage) |
| `registry.k8s.io/sig-storage/livenessprobe:v2.19.0` | CSI health probes |
| `registry.k8s.io/sig-storage/csi-node-driver-registrar:v2.17.0` | Kubelet driver registration |

Image pulls from `registry.k8s.io` were expected when the pods started. The static manifest review did not pull images; the subsequent approved installation pulled the six CSI images. The separate test workload manifest uses `registry.k8s.io/e2e-test-images/busybox:1.29-4`; that BusyBox image has not been pulled. [Pinned controller manifest](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/deploy/v4.13.6/csi-nfs-controller.yaml), [pinned node manifest](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/deploy/v4.13.6/csi-nfs-node.yaml), [pinned RBAC manifest](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/deploy/v4.13.6/rbac-csi-nfs.yaml), [pinned driver info](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/deploy/v4.13.6/csi-nfs-driverinfo.yaml)

Image tags are pinned by the release manifests; registry digests were not resolved in this read-only review. If the project requires immutable image references, resolve and record the six digests before installation.

## NFS permissions and identity mapping

The original `root_squash` export used `/srv/nfs/esp-rwx` mode `0770`, owned by `alexbashiot` (UID/GID 1000). Under that configuration, the CSI controller's root-originated NFS `CreateVolume` request was mapped to the anonymous UID/GID and could not create a PVC subdirectory. The user selected and approved a test-only mapping of all NFS identities to UID/GID 1000 using `all_squash,anonuid=1000,anongid=1000`; this export is now active and a host-originated write/read smoke test passed. This mapping makes test identities equivalent on the share and removes per-user isolation; do not use it for multi-tenant or production data. PVC provisioning and two-pod shared-file checks later passed as recorded below; SAS-specific UID/claim behavior remains untested. Do not use `no_root_squash` as a shortcut. Linux `exports(5)` documents the root/all squash and anonymous UID/GID mapping behavior. [exports(5)](https://www.man7.org/linux/man-pages/man5/exports.5.html)

## Newly found NFS RDMA configuration issue

On 2026-12-14, `nfs-server.service` started and NFSv4.0 appeared in `/proc/fs/nfsd/versions`; TCP 2049 bound only to `127.0.0.1`. The export table showed only the lab export with the expected `root_squash`. However, `journalctl` reported `rpc.nfsd: unable to interpret port name n`. The installed package is `nfs-utils-2.5.4-45.0.1.el9.x86_64`; `nfsconf --get nfsd rdma` returned `n`, and `rdma-port` returned `20049`. The base `/etc/nfs.conf` has active `rdma=y` and `rdma-port=20049`, while the task drop-in overrides `rdma` with `n`. This package's observed behavior does not safely treat that override as a boolean false; it attempts to interpret `n` as an RDMA port/service name. No listener on port 20049 appeared, but the startup warning means the prior claim that `rdma=n` cleanly disabled RDMA was incorrect.

The server was stopped after this discovery; `rpc-statd` was unmasked back to its pre-start inactive/static state. No export or NFS config file was changed during the attempt. The NFS export table was only `/srv/nfs/esp-rwx` for `127.0.0.1`, and no NFS mount was active.

Approved correction: back up `/etc/nfs.conf` and `/etc/nfs.conf.d/esp-lab.conf`; use `nfsconf --unset nfsd rdma` and `nfsconf --unset nfsd rdma-port` to remove the active base entries; install [the reviewed NFS drop-in](../config/nfs/esp-lab.conf), which omits `rdma` entirely; then start NFS and require no `rpc.nfsd` warning, no RDMA entry in `/proc/fs/nfsd/portlist`, and no port 20049 listener before proceeding. Upstream `nfsconf(8)` documents `--unset`; the nfs-utils source change shows RDMA is enabled by a true `rdma` value and the alternate port is read only when enabled. [nfsconf(8)](https://man7.org/linux/man-pages/man8/nfsconf.8.html), [nfs-utils RDMA parsing change](https://kernel.googlesource.com/pub/scm/linux/kernel/git/rw/nfs-utils/%2B/0240df0e8ccf7be2706a6a10a2a620f8eda55275%5E!/)

**Restricted-context attempt after approval on 2026-12-14:** the first privileged check failed because `/usr/bin/sudo` and `/etc/sudo.conf` were presented as owned by `nobody`; no mutation occurred in that attempt. The approved sequence then ran successfully in the host privilege context. The exact commands below are the recorded operation (with a plain pipe used for export verification after process substitution proved unavailable in that context):

```bash
test ! -e /var/tmp/nfs.conf.pre-esp-lab-rdma-fix
test ! -e /var/tmp/esp-lab.conf.pre-esp-lab-rdma-fix
test "$(sudo -n systemctl is-active nfs-server.service || true)" = inactive
sudo -n grep -Fx 'rdma=y' /etc/nfs.conf
sudo -n grep -Fx 'rdma-port=20049' /etc/nfs.conf
sudo -n grep -Fx 'rdma=n' /etc/nfs.conf.d/esp-lab.conf
sudo -n cp -a /etc/nfs.conf /var/tmp/nfs.conf.pre-esp-lab-rdma-fix
sudo -n cp -a /etc/nfs.conf.d/esp-lab.conf /var/tmp/esp-lab.conf.pre-esp-lab-rdma-fix
sudo -n nfsconf --unset nfsd rdma
sudo -n nfsconf --unset nfsd rdma-port
sudo -n install -o root -g root -m 0644 config/nfs/esp-lab.conf /etc/nfs.conf.d/esp-lab.conf
sudo -n systemctl mask --runtime rpc-statd.service
sudo -n systemctl start nfs-server.service
sudo -n systemctl show nfs-server.service nfs-mountd.service rpc-statd.service -p ActiveState -p SubState -p Result -p UnitFileState
sudo -n nfsconf --get nfsd host
sudo -n nfsconf --get nfsd vers3
sudo -n nfsconf --get nfsd vers4.0
sudo -n nfsconf --get nfsd vers4.1
sudo -n nfsconf --get nfsd vers4.2
if sudo -n nfsconf --isset nfsd rdma; then echo 'rdma must be unset' >&2; exit 1; fi
if sudo -n nfsconf --isset nfsd rdma-port; then echo 'rdma-port must be unset' >&2; exit 1; fi
sudo -n cat /proc/fs/nfsd/versions
sudo -n cat /proc/fs/nfsd/portlist
sudo -n journalctl -u nfs-server.service --since '-5 minutes' --no-pager
ss -lntup
```

Before proceeding, verify both `--isset` commands return nonzero, the NFSv4-only versions match the prior test, portlist has no RDMA transport, TCP 2049 is loopback-only, no port 20049 listener exists, and the startup log contains no `rpc.nfsd` warning. Stop and rollback if any check differs.

Rollback if the corrected service fails validation:

```bash
sudo -n systemctl stop nfs-server.service
sudo -n install -o root -g root -m 0644 /var/tmp/nfs.conf.pre-esp-lab-rdma-fix /etc/nfs.conf
sudo -n install -o root -g root -m 0644 /var/tmp/esp-lab.conf.pre-esp-lab-rdma-fix /etc/nfs.conf.d/esp-lab.conf
sudo -n systemctl unmask --runtime rpc-statd.service
sudo -n systemctl show nfs-server.service rpc-statd.service -p ActiveState -p SubState -p UnitFileState
```

This changed `/etc/nfs.conf` by removing only the two active NFSd RDMA keys and replaced the task-specific drop-in without an RDMA value. It starts NFS manually, does not enable it, and did not change packages, kernel, firewall, or Kubernetes. It removed the startup warning and left no RDMA NFS transport. The exact config backups remain available for the documented rollback; if rolling back, stop NFS first and restore the configs, then unmask rpc-statd.

The test pods use UID/GID 1000 solely to validate the proposed single-user test mapping. This does not establish or assume the SAS ESP workload UID/GID. Determine that identity from the ESI-generated workload before using the StorageClass for SAS.

## RWX test manifests and results

The reviewed manifests are applied in the approved test namespace:

- [test namespace](../config/nfs-csi/test-namespace.yaml)
- [test StorageClass](../config/nfs-csi/storageclass-nfs-rwx-test.yaml)
- [RWX PVC](../config/nfs-csi/test-pvc.yaml)
- [two concurrent test pods](../config/nfs-csi/test-pods.yaml)

The StorageClass uses server `127.0.0.1`, the NFSv4 pseudo-root `/`, `nfsvers=4.0`, `proto=tcp`, and `hard`. The `Retain` reclaim policy plus driver `onDelete: retain` are intended to preserve the export data if the PV is later released. The 1Gi PVC size is only Kubernetes bookkeeping; the NFS CSI driver does not create a filesystem quota. The upstream driver documents `server`, `share`, `onDelete`, UID/GID, and mount options. [v4.13.6 driver parameters](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/docs/driver-parameters.md)

The two pods wrote separate records at the same time and read each other's record successfully. This confirms shared visibility and concurrent access from separate pods. The PVC is `Bound` to PV `pvc-6b527517-0585-4ed9-bbe2-6f1443137b1a`, with `RWX` access and `Retain` reclaim policy. Both pods are `Running`, `1/1 Ready`, with zero restarts. Each file is owned by UID/GID 1000 and mode 0644. The BusyBox test image was pulled as needed. This is not a performance, crash-consistency, quota, SAS workload identity, pod-recreation persistence, or production suitability test.

## Execution record and remaining approval gate

Sections A–C below record the preflight, approved NFS setup, and CSI installation already performed. Section D, which creates RWX test Kubernetes resources, has not been run and requires separate explicit approval. The cluster state should be refreshed immediately before that test.

### A. Read-only preflight

```bash
sudo -n systemctl is-active nfs-server.service
sudo -n systemctl is-enabled nfs-server.service
sudo -n cat /proc/fs/nfsd/versions
sudo -n exportfs -v
ss -lntup
sudo -n /usr/local/bin/k3s kubectl get nodes -o wide
sudo -n /usr/local/bin/k3s kubectl get storageclass,pv,pvc -A
sudo -n /usr/local/bin/k3s kubectl -n kube-system get deploy,ds,pods
```

Abort if NFS is not active, NFSv4.0/loopback state changed, the cluster is not Ready, a CSI driver or test objects already exist, or existing cluster state differs from the reviewed baseline. Do not inspect kubeconfig contents.

### B. Fetch and verify the source, then install CSI

After explicit approval for source download, registry pulls, and cluster installation:

```bash
git clone --depth 1 --branch v4.13.6 https://github.com/kubernetes-csi/csi-driver-nfs.git /tmp/csi-driver-nfs-v4.13.6
git -C /tmp/csi-driver-nfs-v4.13.6 rev-parse HEAD
test -s /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/rbac-csi-nfs.yaml
test -s /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-driverinfo.yaml
test -s /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-controller.yaml
test -s /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-node.yaml
git -C /tmp/csi-driver-nfs-v4.13.6 show --no-patch --format=fuller v4.13.6
```

Review the checked-out files and confirm the tag resolves to the signed upstream release commit before applying. Then server-side dry-run and apply the exact versioned manifests:

```bash
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/rbac-csi-nfs.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-driverinfo.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-controller.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-node.yaml
sudo -n /usr/local/bin/k3s kubectl apply -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/rbac-csi-nfs.yaml
sudo -n /usr/local/bin/k3s kubectl apply -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-driverinfo.yaml
sudo -n /usr/local/bin/k3s kubectl apply -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-controller.yaml
sudo -n /usr/local/bin/k3s kubectl apply -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-node.yaml
sudo -n /usr/local/bin/k3s kubectl -n kube-system rollout status deployment/csi-nfs-controller --timeout=180s
sudo -n /usr/local/bin/k3s kubectl -n kube-system rollout status daemonset/csi-nfs-node --timeout=180s
sudo -n /usr/local/bin/k3s kubectl -n kube-system get pods -o wide -l app=csi-nfs-controller
sudo -n /usr/local/bin/k3s kubectl -n kube-system get pods -o wide -l app=csi-nfs-node
```

The source clone is kept in `/tmp`; it is not a repository change. No packages are installed. Applying creates the cluster-wide RBAC/CSIDriver and privileged `kube-system` workloads; pods pull the six CSI images listed above. Do not continue to test resources if any dry-run, apply, rollout, or validation fails. Do not install snapshot CRDs/controller.

**Approved installation completed on 2026-12-14:** the cluster preflight found node `espone` Ready, only the existing `local-path` StorageClass, no PV/PVC, and no existing NFS CSI objects. The source checkout is `/tmp/csi-driver-nfs-v4.13.6`, at commit `ef097104fe8d06ee3f8a81cb04be39f6eba0ff6f` for tag `v4.13.6`. The local `git tag -v` check reported that the tag is a lightweight tag; `git verify-commit` could not check the signature because the local keyring lacked public key `B5690EEEBB952194`. GitHub's public commit verification API returned `verified: true`, `reason: valid` for this exact SHA. All four expected versioned manifests were present. Server-side dry-run passed for RBAC, CSIDriver, controller, and node manifests; all four were applied successfully. The controller Deployment and node DaemonSet rolled out successfully. Controller pod `csi-nfs-controller-d5b8c6f76-rnvd6` is `5/5 Running`, node pod `csi-nfs-node-rnvq5` is `3/3 Running`, both with zero restarts. `CSIDriver nfs.csi.k8s.io` is registered. Six pinned CSI images were pulled as required. No snapshot CRDs/controller, StorageClass, PV/PVC, namespace, or test pod was created.

Read-only validation command results: `kubectl get nodes -o wide` showed `espone Ready`; `kubectl get storageclass,pv,pvc -A` still showed only `local-path`; `kubectl -n kube-system get pods -o wide -l app=csi-nfs-controller` and `...app=csi-nfs-node` showed the ready pods above; `kubectl get csidriver nfs.csi.k8s.io -o wide` showed the driver.

### C. NFS export identity mapping (approved and completed 2026-12-14)

The selected export line is staged in [the local export template](../config/nfs/esp-lab.exports). The following sequence checked the baseline, retained a copy of the current file, installed the selected line, and reloaded the export table without restarting NFS:

```bash
test "$(id -u alexbashiot)" -eq 1000
test "$(id -g alexbashiot)" -eq 1000
test ! -e /var/tmp/esp-lab.exports.pre-all-squash
test ! -e /var/tmp/sas-esp-nfs-client
sudo -n systemctl is-active nfs-server.service
sudo -n grep -Fx '/srv/nfs/esp-rwx 127.0.0.1(rw,sync,root_squash,no_subtree_check,fsid=0)' /etc/exports.d/esp-lab.exports
sudo -n exportfs -v
sudo -n cp -a /etc/exports.d/esp-lab.exports /var/tmp/esp-lab.exports.pre-all-squash
sudo -n install -o root -g root -m 0644 config/nfs/esp-lab.exports /etc/exports.d/esp-lab.exports
sudo -n exportfs -ra
sudo -n exportfs -v
```

Abort before mutation if the UID/GID is not 1000/1000, the backup or temporary mountpoint already exists, NFS is not active, the current file/export differs from the recorded `root_squash` baseline, or any unrelated export exists. `exportfs -ra` reloads the configured export table; no service restart, kernel, firewall, or Kubernetes change is included.

**Preflight, service correction, and export/test history on 2026-12-14:** the first identity/path checks reported UID/GID 1000/1000 and both candidate paths absent, then `systemctl is-active nfs-server.service` returned `inactive`; no mutation happened in that first attempt. After the user separately approved startup, the preflight confirmed the expected base/drop-in/export files, no unrelated `.exports` file, and an empty effective export table while stopped. The inactive `rpc-statd` service was runtime-masked, then `nfs-server` was started manually. NFSv4.0 versions and the root-squashed lab export loaded; TCP 2049 bound only to `127.0.0.1`. The startup log contained `rpc.nfsd: unable to interpret port name n`, and no RDMA listener was present. The export permission change, backup, `exportfs -ra`, and host mount/write test were not run.

After confirming no NFS mount was active and that the only loaded export was the lab export, the approved rollback ran `sudo -n systemctl stop nfs-server.service` and `sudo -n systemctl unmask --runtime rpc-statd.service`. Final state: NFS server/mountd inactive, `rpc-statd` inactive/static/unmasked, `rpc-statd-notify` still active/exited, rpcbind still active, and no TCP 2049 listener. Service remains disabled at boot. The user then approved the base NFS config correction. The first retry from the restricted context failed before privileged checks because the environment's sudo file ownership was invalid; no state changed. The same approved correction then ran in the host privilege context: backups were created at `/var/tmp/nfs.conf.pre-esp-lab-rdma-fix` and `/var/tmp/esp-lab.conf.pre-esp-lab-rdma-fix`; `nfsconf --unset nfsd rdma` and `nfsconf --unset nfsd rdma-port` were applied; the reviewed drop-in was installed; `rpc-statd` was runtime-masked; and NFS was started manually. Both RDMA `--isset` checks returned nonzero, `/proc/fs/nfsd/versions` remained `-3 +4 -4.1 -4.2`, `/proc/fs/nfsd/portlist` showed `tcp 2049`, TCP 2049 listened only on `127.0.0.1`, port 20049 had no listener, and the new startup journal contained no `rpc.nfsd` warning. NFS server unit was active/exited, mountd active/running, rpc-statd inactive/runtime-masked; NFS remains disabled at boot.

The already-approved export change then backed up the prior export at `/var/tmp/esp-lab.exports.pre-all-squash`, installed the staged `all_squash,anonuid=1000,anongid=1000` line, and ran `exportfs -ra`. Effective `exportfs -v` showed the lab export only, for `127.0.0.1`, with `all_squash`, anonymous UID/GID 1000, and `root_squash` (the latter is listed but superseded for mapping by `all_squash`). The host-only NFSv4.0 test mounted `127.0.0.1:/`, wrote a file through the root-originated request, and verified the content as `alexbashiot`; it passed. The test file/directory, mount, and mountpoint were removed. At this point in the NFS identity-mapping sequence, no NFS CSI driver or Kubernetes object had yet been installed/created; CSI was installed later as recorded above.

This host-only test verifies NFS identity mapping but does not prove CSI directory provisioning, pod-to-loopback behavior, SAS workload permissions, or Kubernetes RWX. The previously executed smoke-test command sequence is recorded below. It checks a root-originated write (which `all_squash` maps to UID/GID 1000) and confirms the file can be read by `alexbashiot`:

```bash
sudo -n install -d -o alexbashiot -g alexbashiot -m 0750 /var/tmp/sas-esp-nfs-client
sudo -n mount -t nfs -o vers=4.0,proto=tcp,hard 127.0.0.1:/ /var/tmp/sas-esp-nfs-client
sudo -n install -d -m 0770 /var/tmp/sas-esp-nfs-client/.all-squash-smoke
sudo -n sh -c 'printf "%s\n" all-squash-root-write > /var/tmp/sas-esp-nfs-client/.all-squash-smoke/result.txt'
sudo -n -u alexbashiot test "$(cat /var/tmp/sas-esp-nfs-client/.all-squash-smoke/result.txt)" = all-squash-root-write
sudo -n rm /var/tmp/sas-esp-nfs-client/.all-squash-smoke/result.txt
sudo -n rmdir /var/tmp/sas-esp-nfs-client/.all-squash-smoke
sudo -n umount /var/tmp/sas-esp-nfs-client
sudo -n rmdir /var/tmp/sas-esp-nfs-client
```

This verifies the host's NFS identity mapping only. It does not prove CSI directory provisioning, pod-to-loopback behavior, or SAS workload permissions.

Rollback to the previous export configuration (only after the mount is unmounted) is:

```bash
sudo -n install -o root -g root -m 0644 /var/tmp/esp-lab.exports.pre-all-squash /etc/exports.d/esp-lab.exports
sudo -n exportfs -ra
sudo -n cat /etc/exports.d/esp-lab.exports
sudo -n exportfs -v
```

This restores the prior `root_squash` export, preserving the backup for review. The export permission change and host test were approved and completed. CSI installation was approved and completed; Kubernetes test resources remain a separate approval gate.

### D. RWX Kubernetes test (approved and completed 2026-12-14)

The user approved creation of the namespace, StorageClass, PVC/PV, and two test pods, including a possible BusyBox image pull. The first server-side dry-run of all four manifests stopped at the PVC because server-side dry-run does not persist the namespace created earlier in dry-run mode. No resources were created by that attempt. The namespace was then applied separately; subsequent dry-runs for the StorageClass, PVC, and test pods passed. The StorageClass, PVC, and pods were applied, and the RWX cross-read checks passed.

The first dry-run attempt was:

```bash
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f config/nfs-csi/test-namespace.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f config/nfs-csi/storageclass-nfs-rwx-test.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f config/nfs-csi/test-pvc.yaml
```

The first two commands passed; the PVC dry-run returned `namespaces "nfs-rwx-test" not found`, so the shell stopped before the first attempt's pod dry-run. No resources were created by server-side dry-run.

The successful execution sequence was:

```bash
sudo -n /usr/local/bin/k3s kubectl apply -f config/nfs-csi/test-namespace.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f config/nfs-csi/storageclass-nfs-rwx-test.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f config/nfs-csi/test-pvc.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f config/nfs-csi/test-pods.yaml
sudo -n /usr/local/bin/k3s kubectl apply -f config/nfs-csi/storageclass-nfs-rwx-test.yaml
sudo -n /usr/local/bin/k3s kubectl apply -f config/nfs-csi/test-pvc.yaml
sudo -n /usr/local/bin/k3s kubectl -n nfs-rwx-test wait --for=jsonpath='{.status.phase}'=Bound pvc/nfs-rwx-test --timeout=180s
sudo -n /usr/local/bin/k3s kubectl apply -f config/nfs-csi/test-pods.yaml
sudo -n /usr/local/bin/k3s kubectl -n nfs-rwx-test wait --for=condition=Ready pod/nfs-rwx-a pod/nfs-rwx-b --timeout=180s
sudo -n /usr/local/bin/k3s kubectl -n nfs-rwx-test exec nfs-rwx-a -- sh -ec 'test "$(cat /data/from-a)" = from-a; test "$(cat /data/from-b)" = from-b'
sudo -n /usr/local/bin/k3s kubectl -n nfs-rwx-test exec nfs-rwx-b -- sh -ec 'test "$(cat /data/from-a)" = from-a; test "$(cat /data/from-b)" = from-b'
sudo -n /usr/local/bin/k3s kubectl -n nfs-rwx-test get pvc,pods -o wide
sudo -n /usr/local/bin/k3s kubectl get pv -o wide
sudo -n /usr/local/bin/k3s kubectl describe storageclass nfs-rwx-test
```

The test created namespace `nfs-rwx-test`, cluster-scoped StorageClass `nfs-rwx-test`, PVC/PV, and two pods. The pod manifest pulled `registry.k8s.io/e2e-test-images/busybox:1.29-4`. The exact dry-run, apply, wait, and exec commands above were run, with namespace creation moved before namespaced dry-runs as described. Do not clean up the test claim or data automatically. PV/claim and namespace deletion, and CSI uninstall, require a separately reviewed retention/cleanup plan and explicit approval.

## Rollback boundaries

- Stop on any failed preflight, server-side dry-run, install, readiness check, or test validation.
- CSI uninstall removes cluster-scoped RBAC and the `CSIDriver`, plus the controller Deployment and node DaemonSet; this is a separate destructive operation and needs a new review/approval. Do not run upstream uninstall scripts automatically.
- If a later rollback is approved, and only after confirming no NFS CSI PV/PVC or workload mounts exist, the candidate exact removal sequence is:

  ```bash
  sudo -n /usr/local/bin/k3s kubectl delete -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-node.yaml
  sudo -n /usr/local/bin/k3s kubectl delete -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-controller.yaml
  sudo -n /usr/local/bin/k3s kubectl delete -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/csi-nfs-driverinfo.yaml
  sudo -n /usr/local/bin/k3s kubectl delete -f /tmp/csi-driver-nfs-v4.13.6/deploy/v4.13.6/rbac-csi-nfs.yaml
  ```

  These `kubectl delete` commands are not authorized by approval to install CSI; they require separate explicit approval if rollback becomes necessary. Preserve the `/tmp` source checkout until rollback decisions are complete.
- Preserve the NFS export directory, PV/PVC, and test files until retention has been reviewed. Do not delete the namespace, PV, or PVC as routine cleanup.
- The NFS permission change has its own rollback plan and must restore the exact prior export line, then verify the effective export and mount behavior.

## Current gate and next action

The user-selected `all_squash` mapping and approved RDMA correction are applied; clean NFS startup and the host identity-mapping smoke test passed. NFS is manually active, loopback-only on TCP 2049, and disabled at boot. The export is limited to `127.0.0.1`. NFS CSI `v4.13.6` is installed and healthy. The approved RWX test claim is Bound, and both test pods successfully read files written by the other. The namespace, StorageClass, PVC/PV, pods, and test data remain in the cluster; do not delete them without separate approval. This test does not yet validate the actual SAS ESI-generated claim/UID or pod-recreation persistence.

### E. RWO smoke test (approved and completed 2026-12-14)

The user approved the basic RWO test manifest `config/nfs-csi/rwo-test.yaml`. An initial attempt from the restricted sandbox stopped before `kubectl` because its `sudo` binary had invalid root ownership/mode. The same approved command sequence then ran successfully in the authorized host execution environment:

```bash
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f config/nfs-csi/rwo-test.yaml
sudo -n /usr/local/bin/k3s kubectl apply -f config/nfs-csi/rwo-test.yaml
sudo -n /usr/local/bin/k3s kubectl -n nfs-rwx-test wait --for=jsonpath='{.status.phase}'=Bound pvc/local-path-rwo-test --timeout=120s
sudo -n /usr/local/bin/k3s kubectl -n nfs-rwx-test wait --for=jsonpath='{.status.phase}'=Succeeded pod/local-path-rwo-test --timeout=120s
sudo -n /usr/local/bin/k3s kubectl -n nfs-rwx-test get pvc,pod -o wide
```

Results: server-side dry-run and apply both succeeded. PVC `local-path-rwo-test` is `Bound` to PV `pvc-ed3bf997-bccc-4d9d-87e7-3b3ea913d3b5`, with `1Gi`, `RWO`, and StorageClass `local-path`. Pod `local-path-rwo-test` reached `Completed` with zero restarts; its command wrote `/data/rwo-check.txt` and read back the expected value. The pod manifest uses the BusyBox image already pulled for the RWX test and `imagePullPolicy: Never`, so this test did not contact an image registry. The PVC/PV and completed pod remain in the namespace; the local-path StorageClass has reclaim policy `Delete`, so do not delete the claim without a separate approved cleanup plan.

## Upstream references

- [v4.13.6 install instructions](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/docs/install-csi-driver-v4.13.6.md)
- [v4.13.6 installer source](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/deploy/install-driver.sh)
- [v4.13.6 StorageClass parameters](https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/v4.13.6/docs/driver-parameters.md)
- [NFS `exports(5)` identity mapping](https://www.man7.org/linux/man-pages/man5/exports.5.html)
