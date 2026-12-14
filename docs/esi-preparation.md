# SAS ESP ESI preparation

Updated: 2026-12-08. This is a preparation artifact for the user's SAS ESP LTS 2026.09 order `0BZQNW`, using the supplied ESI guide v_076. It does not initialize or run ESI, download SAS images, apply cluster resources, create a TLS Secret, or install tools.

## Confirmed decisions and remaining inputs

| Input | Current status |
|---|---|
| Product/order | Confirmed: ESP Standalone, LTS `2026.09`, order `0BZQNW`; the order archive identifies R/P release `20261204.1796421930386`. |
| ESI instructions | Confirmed from supplied [`docs/espex.pdf`](espex.pdf), v_076, own-Kubernetes-cluster procedure, especially pp. 29–33 and TLS post-deployment instructions on p. 37. |
| Kubernetes/ingress | K3s `v1.36.7+k3s1` and Contour `v1.33.8` are installed. The temporary route has been validated from WSL and Windows. |
| RWO StorageClass | Confirmed in cluster inventory: `local-path` is the only/default StorageClass (`rancher.io/local-path`, reclaim policy `Delete`, `WaitForFirstConsumer`, expansion disabled). It remains a candidate; no PVC binding/mount/persistence test exists. |
| RWX StorageClass | Unresolved. The in-distro NFSv4.0 server/export and all-squash identity mapping are host-tested. NFS CSI v4.13.6 is installed and healthy; a test RWX StorageClass/PVC bound and two pods passed cross-read validation. The SAS ESI claim and permissions remain unverified. |
| ESI FQDN | Unresolved. `espone.test` is a proposal, not an approved ESI hostname. The temporary route hostname is only `contour-test.espone.test`. |
| TLS certificate/Secret | Not created. ESI guide requires the Contour Secret to contain a certificate matching the deployed FQDN. A lab self-signed certificate is an option described by SAS, but needs hostname selection and separate approval to create/apply. |
| ESI image and SAS credentials | Not obtained or inspected. Do not copy credentials from the order archive into this repo or chat. The order archive remains ignored by Git. |
| `yq` / SAS Mirror Manager | Availability needs a fresh target check. The earlier preflight found both absent; that preflight predates K3s and Contour installation. |

## Approved read-only cluster inventory — 2026-12-08

The user approved the following read-only commands. No Secret data was requested or returned:

```bash
sudo -n /usr/local/bin/k3s kubectl get nodes -o wide
sudo -n /usr/local/bin/k3s kubectl get storageclass -o wide
sudo -n /usr/local/bin/k3s kubectl get persistentvolumes
sudo -n /usr/local/bin/k3s kubectl get persistentvolumeclaims --all-namespaces
sudo -n /usr/local/bin/k3s kubectl get namespaces
sudo -n /usr/local/bin/k3s kubectl -n projectcontour get pods,svc
sudo -n /usr/local/bin/k3s kubectl -n contour-test get pods,svc,httpproxy
```

Results:

- Node `espone` is `Ready`, K3s `v1.36.7+k3s1`, runtime `containerd://2.3.7-k3s1.36`, current INTERNAL-IP `172.18.202.179`.
- At the 2026-12-08 inventory, only the default `local-path` StorageClass existed and no PV/PVC or RWX StorageClass existed. The current 2026-12-14 state additionally includes the `nfs-rwx-test` StorageClass and a Bound RWX PVC/PV from the two-pod test; the ESI storage gate still requires confirming its generated claims and permissions.
- Namespaces include `contour-test` and `projectcontour`; no ESP namespace exists yet.
- Contour pods are Running/Ready; Envoy Service is ClusterIP on 80/443. Temporary `echo` pod and ClusterIP Service are present, and its HTTPProxy remains `valid` for `contour-test.espone.test`.
- Snapshot showed restart counts of 1 for both Contour replicas, 2 for Envoy, and 1 for echo; each was Running/Ready at query time. This inventory does not identify the restart causes; investigate only if a later stability check requires it.

This verifies the StorageClass object and current cluster state, not actual RWO persistence or NFS/RWX functionality. No Kubernetes resources were changed by the inventory.

## NFS security constraints

The node inventory reports WSL kernel `6.18.58.1-microsoft-standard-WSL2`. Whether Microsoft's exact build contains a backport for CVE-2026-99362 has not been verified. The user has ruled out changing the WSL kernel and specified a test-only environment that is neither internet-exposed nor intended to provide services.

The 2026-12-08 host test used NFSv4.0, with NFSv3/v4.1/v4.2 disabled, loopback-only binding, a dedicated Linux filesystem export, and manual service startup. The local v4.0 mount and read/write test passed. A 2026-12-14 restart exposed a warning from the `rdma=n` setting. The base RDMA keys were then unset and the task drop-in replaced without an RDMA setting; corrected startup had no warning and no RDMA listener. This is not a kernel fix or a production security recommendation. The NFS CSI v4.13.6 controller and node pods are installed and healthy. A test PVC provisioned and two pods passed cross-read validation, confirming the generic host-network CSI-to-loopback path. SAS workload permissions and ESI-generated claim compatibility remain unverified. See the [NFS RWX storage plan](nfs-rwx-plan.md), [CSI stage plan](nfs-csi-stage-plan.md), and [preflight/test record](nfs-rwx-preflight.md). References: [Linux CVE announcement](https://lists.openwall.net/linux-cve-announce/2026/11/19/36) and [Red Hat advisory](https://access.redhat.com/security/cve/cve-2026-99362).

## Reviewed configuration template

[`config/esp/sas-esp-esi.yaml.example`](../config/esp/sas-esp-esi.yaml.example) records the configuration structure shown by SAS for an existing Kubernetes cluster. Its fields are taken from the own-cluster example in the supplied guide; it contains no usable credentials or real license path. It must not be passed to ESI as-is.

The ESI-specific inputs from that example are:

- order number and Orders API client ID/secret;
- container registry credentials (or an explicitly selected mirror registry);
- RWO PostgreSQL and RWX ESP project StorageClass names;
- target namespace and FQDN;
- `ingressController: contour` and the name of the matching TLS Secret;
- kubeconfig copied into the private ESI working directory;
- the order license at the container path `/workspace/order/license.jwt`.

The v_076 guide allows cadence `lts` with version `2026.09`; those values are populated in the example. It also specifies `providerName: byoc`, and maps the ESI work directory to `/workspace` in the container. No `tlsMode` is added: the guide's `tlsMode` example applies to Microsoft Azure, not this BYOC configuration.

## Safe work-directory and secret handling

SAS says the ESI work directory contains credentials and encryption keys. Create it outside this repository, under the Linux filesystem, with restrictive permissions (the guide uses `umask 0077`). Keep the order license, copied kubeconfig, populated ESI YAML, ESI logs, and generated image manifest in that directory. Do not stage or commit any of them.

The sample helper runs Docker and mounts the work directory at `/workspace`. This account's Docker socket requires sudo, while the helper computes its container UID/GID from the invoking account. Before creating a helper or executing it, choose and review a root-mediated invocation that preserves access to the private work directory and does not print credentials. Do not add the account to the `docker` group as a shortcut; Docker daemon access is effectively root-equivalent.

## Stage gates before ESI initialization

1. **Read-only cluster inventory:** confirm the current node, StorageClasses, namespaces, existing PVCs, Contour and test route. Do not assume a StorageClass name from old notes.
2. **RWO validation:** test a disposable RWO claim against the actual candidate and confirm binding, pod mount, write, and persistence. Retain the successful PVC or remove it only after a separately reviewed cleanup plan.
3. **RWX implementation and test:** validate the NFS server and NFS CSI path, then prove two separate pods can mount and concurrently read/write the same claim. This is still a blocking storage gate for ESI.
4. **Ingress inputs:** confirm the ESI FQDN and Windows resolution approach. Generate/store the matching certificate and create its TLS Secret only under separate approval. The SAS guide places the certificate-secret creation in post-deployment tasks for this topology; validate the intended sequence against the selected ESI build before exposing the deployment.
5. **Tool inventory:** verify `docker`, K3s kubectl access, `yq` (Mike Farah implementation), and `mirrormgr`. Pin/verify a `yq` release and checksum before any installation. The v_076 guide lists these tools and SAS Mirror Manager as requirements.
6. **ESI image resolution:** SAS's guide uses `mirrormgr list remote docker tags --latest --deployment-data "$SAS_ORDER_CERTS_ZIP"` to discover the order's standalone-installer image and `mirrormgr list remote docker login ...` to obtain registry credentials. This has not been run: it needs the private order certificates ZIP and SAS network access. Do not expose command output containing credentials.
7. **ESI image pull:** `docker login` and `docker pull` download/authenticate the SAS installer image. Both require separate explicit approval. Confirm free space first; earlier discovery showed 62 GiB available on Windows C: at that time, but the exact SAS image and total workload image size are not known.
8. **Configuration initialization:** `sas-esp-esi.sh configuration initialize` contacts SAS APIs and writes derived configuration and an image manifest into the private work directory. It is not a dry run and has not been run. Review its network calls, output paths, and secrets handling, then obtain explicit approval.
9. **Deployment:** `sas-esp-esi.sh workflow run` creates/modifies Kubernetes resources and may download workload images. This is a separate approval gate after storage, TLS inputs, image manifest, and final configuration review.

The exact own-cluster configuration and command procedures are in the user-supplied v_076 guide. The guide's general host assumptions say RHEL 8; the project accepts Oracle Linux 9.5, but the guide does not establish explicit SAS certification of OL 9.5 under WSL2.

## Next proposed action: approve and run the RWX Kubernetes test

The user decided not to change the WSL kernel and specified a test-only environment. The NFSv4.0 loopback server configuration and host mount/write path were validated on 2026-12-08. On 2026-12-14, a service start logged `rpc.nfsd: unable to interpret port name n` due to `rdma=n`; the approved correction unset the active base RDMA keys and removed RDMA from the task drop-in. NFS then started cleanly, the approved all-squash UID/GID 1000 export was applied, and the host mount/write/read smoke test passed. The pinned CSI review, installation record, and disposable RWX test manifests are in [the NFS CSI stage plan](nfs-csi-stage-plan.md). NFS CSI v4.13.6 is installed and healthy; the test namespace, StorageClass, PVC, and two pods are now present and passed cross-read validation. The test claim must validate two-pod read/write and actual SAS workload ownership before ESI. See [NFS RWX preflight and host test](nfs-rwx-preflight.md) and [NFS RWX plan](nfs-rwx-plan.md).

## Commands run during this preparation

Read-only repository/documentation commands run: `cat AGENTS.md`; `rg -n ... docs README.md config scripts`; `rg --files docs config scripts`; `sed` on `docs/stage3-installation-plan.md`, `docs/stage2-preparation.md`, `docs/order-data-review.md`, `docs/installation-plan.md`, and `docs/compatibility-assessment.md`; `find config/esp -maxdepth 2 -type f -print`; `pdftotext -layout docs/espex.pdf /tmp/espex-extract.txt`; `rg`/`sed` over `/tmp/espex-extract.txt`; and `git status --short`. The approved cluster and NFS target commands are recorded in the corresponding sections of [NFS preflight/test](nfs-rwx-preflight.md) and [NFS plan](nfs-rwx-plan.md). Read-only web research checked the official Linux CVE announcement, Red Hat advisory, Microsoft WSL kernel release notes, Oracle Linux NFS documentation, and NFS CSI upstream documentation. The approved NFS setup changed only the documented distro-local NFS files, export directory and temporary runtime service mask. No package installation, image download, credential read, TLS/secret creation, Kubernetes change, or ESI command was performed.

## References

- SAS ESP ESI v_076, supplied locally as [`docs/espex.pdf`](espex.pdf), own-Kubernetes-cluster procedure and post-deployment TLS task.
- [SAS ESP Kubernetes/ESI guide v_076](https://documentation.sas.com/doc/en/espcdc/v_076/espex/n1h32i4ez0kadvn1rwbuiaclx2q4.htm#p0ne7aaxz22vcin1q5wbry9v5kky)
- [SAS Viya Install Center](https://support.sas.com/en/documentation/install-center/viya.html) (SAS directs users to the order-specific guide for Mirror Manager download/usage).
- [Mike Farah yq official releases](https://github.com/mikefarah/yq/releases) and [installation instructions](https://github.com/mikefarah/yq#install).
- [CVE-2026-99362 Linux kernel announcement](https://lists.openwall.net/linux-cve-announce/2026/11/19/36), [Red Hat mitigation details](https://access.redhat.com/security/cve/cve-2026-99362), and [Microsoft WSL kernel releases](https://github.com/microsoft/WSL2-Linux-Kernel/releases).
- [Oracle Linux 9 NFS server configuration](https://docs.oracle.com/en/operating-systems/oracle-linux/9/nfs/configuring-nfs-server.html) and [NFS CSI driver requirements](https://github.com/kubernetes-csi/csi-driver-nfs).
