# SAS ESP ESI preparation

Updated: 2026-12-16. This preparation record covers the user's SAS ESP LTS 2026.09 order `0BZQNW`, using the supplied ESI guide v_076. ESI configuration initialization succeeded and all nine SAS workload images were imported into K3s containerd; no ESP deployment resources have been applied.

## Confirmed decisions and remaining inputs

| Input | Current status |
|---|---|
| Product/order | Confirmed: ESP Standalone, LTS `2026.09`, order `0BZQNW`; the order archive identifies R/P release `20261204.1796421930386`. |
| ESI instructions | Confirmed from supplied [`docs/espex.pdf`](espex.pdf), v_076, own-Kubernetes-cluster procedure, especially pp. 29–33 and TLS post-deployment instructions on p. 37. |
| Kubernetes/ingress | K3s `v1.36.7+k3s1` and Contour `v1.33.8` are installed. The temporary route has been validated from WSL and Windows. |
| RWO StorageClass | Basic test passed: PVC `local-path-rwo-test` bound to `local-path`; test pod completed a mounted write/read. PV/PVC remain present. |
| RWX StorageClass | Generic RWX test passed: test PVC bound and two pods passed cross-read validation. SAS ESI claim and workload permissions remain unverified. |
| ESI FQDN | The private scaffold contains `espone.test`. On 2026-12-16, the user reported adding a Windows hosts entry mapping it to `172.18.202.179`; `ping espone.test` resolved to that IP and received four replies. This confirms Windows name resolution and ICMP reachability. HTTPS routing and SAS-hostname TLS remain unverified; the temporary route hostname is `contour-test.espone.test`. |
| TLS certificate/Secret | Not created yet. `espone.test` is the selected FQDN. Per the ESI guide, create the Contour TLS Secret after deployment with a certificate for this hostname; approve the certificate/Secret creation before applying it. HTTPS and certificate validation remain post-deployment checks. |
| ESI image and SAS credentials | The x64 ESI image tag is `cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-standalone-installer:1.28.1-20261209.1796829795668`. It was pulled on a SAS-internal PC, transferred to the ignored `config/mirrormgr/` directory, and loaded into the local Docker image store on 2026-12-15. The transferred OCI archive SHA-256 is `270057fae781a63fca8df1483d3884fa77ae93826174458bd3a90a2e6fb4082e`; Docker reports image digest `sha256:9f27e45b7f612d18a83998949d583e533720093f0136937f00c1fad36e1067b4`. The user reports both credentials pairs are in the private config; ESI initialization later succeeded. Values have not been read back. Do not copy credentials into chat or source control. |
| `yq` / SAS Mirror Manager | `mirrormgr` v0.41.0 is present under ignored `config/mirrormgr/`. Mike Farah `yq` v4.54.3 is now installed project-locally at `config/mirrormgr/bin/yq`; its SHA-256 matched the published Linux amd64 release digest. WSL DNS still cannot resolve the SAS entitlement hosts. Details: [`sas-mirror-manager-preparation.md`](sas-mirror-manager-preparation.md). |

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

## Read-only ESI preflight — 2026-12-15

The user approved a read-only preflight before ESI initialization. From the live target environment, `sudo -n /usr/local/bin/k3s kubectl get nodes -o wide` showed node `espone` Ready on K3s `v1.36.7+k3s1`; `sudo -n /usr/local/bin/k3s kubectl get storageclass -o wide` showed `local-path` (default RWO candidate) and `nfs-rwx-test` (NFS CSI RWX test class). No Kubernetes objects were changed.

Network check for the current SAS Orders API endpoint:

```bash
getent ahosts api.apiproxy.sas.com
curl --silent --show-error --output /dev/null \
  --write-out 'http_status=%{http_code}\nremote_ip=%{remote_ip}\ntls_verify_result=%{ssl_verify_result}\n' \
  --connect-timeout 8 --max-time 15 https://api.apiproxy.sas.com/mysas/
```

The restricted command sandbox could not resolve the hostname. Repeating the same read-only commands in the live target context succeeded: DNS resolved `api.apiproxy.sas.com` to `20.241.185.11`; HTTPS connected to that address with TLS verification result `0` and returned HTTP `401` on the unauthenticated base-path request. The `401` is expected without API credentials; this confirms DNS and TLS reachability, not that the configured Client ID/Secret or order authorization are valid. No credentials were sent and no network settings were changed. SAS currently documents the API base URL as `https://api.apiproxy.sas.com/mysas` and notes the old `api.sas.com` route's authentication transition.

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

The v_076 guide allows cadence `lts` with version `2026.09`; those values are populated in the example. It also specifies `providerName: byoc`, and maps the ESI work directory to `/workspace` in the container. The own-cluster example omits `tlsMode`; the supplied guide documents that setting under “Configure the Linkerd Service Mesh (Microsoft Azure Only).” The post-initialization private config now contains `infrastructure.tlsMode: full-stack`, although its pre-initialization snapshots did not. This BYOC behavior is unresolved; do not assume the field is valid or ignored before `workflow run`.

## Why ESI credentials remain relevant when images are transferred

The ESI image already transferred into this lab is only the installer. SAS workload images are separate. The supplied v_076 BYOC configuration example contains both `order.credentials.clientId/clientSecret` and `credentials.containerRegistries.cr.sas.com.username/password`.

- The Orders API client ID and secret are ESI configuration inputs used when initializing the order configuration against SAS services. Downloading an image on another PC does not provide these values or replace that ESI initialization step.
- The SAS Container Registry username and password authenticate pulls from `cr.sas.com`. They are not needed to load the already-transferred ESI installer tar. They remain relevant if ESI or K3s must pull any workload image from SAS. If all workload images are acquired elsewhere, they still must be made available to K3s containerd or to a configured mirror by a documented method; Docker's image store is separate from K3s's containerd store.
- The v_076 guide's BYOC example does not document omitting either credential pair. The user reports both pairs are now entered in the protected local configuration. Do not put their values in Git or chat.

### Obtain the SAS Viya Orders API client credentials

The ESI guide points to the SAS Viya Orders API authentication instructions. Sign in to the [SAS Developer Portal](https://developer.sas.com/rest-apis/mysas/docs/getting-started/authentication) with the SAS Profile that has access to the order, select **+ New APP**, enter an application name and description, and create it. The portal presents one Client ID and two Client Secret values; save them in an approved password manager at creation time because the portal does not show the secret values again. Put the Client ID and one of its secrets into `order.credentials.clientId` and `order.credentials.clientSecret` in the private ESI YAML. Do not put them in chat or tracked files. See also the [SAS Viya Orders API overview](https://developer.sas.com/rest-apis/mysas/docs/overview).

## Safe work-directory and secret handling

SAS says the ESI work directory contains credentials and encryption keys. Following the user's project-local workspace preference, use `config/esp/private/` under the Linux filesystem; this directory is Git-ignored and currently mode 0700. The order license was extracted from the supplied order ZIP to `config/esp/private/order/license.jwt` with mode 0600. The initialized v_076 configuration is at `config/esp/private/sas-esp-esi.yaml` with mode 0600. It contains the staged FQDN `espone.test`, tested storage class candidates `local-path` and `nfs-rwx-test`, Contour, namespace `esp-lab`, the selected cadence and order. Confirm the FQDN value before `workflow run`. The user reports all four API/registry credential values are entered; they have not been read back. After explicit approval, kubeconfig was copied to `config/esp/private/kubeconfig.yaml`, owned by `alexbashiot:alexbashiot` with mode 0600; it grants cluster administration. Keep all private files in this ignored directory; do not stage or commit them.

## Generated workload image manifest

The ESI-generated `config/esp/private/deploy/sas-esp-esi-images.yaml` is mode 0600 and lists these nine source images. All nine corresponding references were imported into K3s containerd namespace `k8s.io` on 2026-12-16 and verified present for `linux/amd64`.

| Component | Image |
|---|---|
| ESP Computational Operator | `cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-esp-operator:10.756.10-20261127.1795795999974` |
| ESP Server | `cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-server-app:10.778.37-20261203.1796259043565` |
| ESP Stream Manager | `cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-manager-app:7.78.98-20261210.1796896132598` |
| ESP Stream Meter | `cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-metering-app:10.778.42-20261210.1796893963636` |
| ESP Studio | `cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-studio-app:7.78.102-20261210.1796896276352` |
| Keycloak | `quay.io/keycloak/keycloak:26.8.2` |
| Keycloak Theme | `cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-iot-keycloak-theme:1.3.15-20261201.1796136095097` |
| OAuth2 Proxy | `quay.io/oauth2-proxy/oauth2-proxy:v7.15.6` |
| Postgres database | `docker.io/library/postgres:16.16-alpine3.24` |

The manifest has no `mirror` entries. The target uses K3s containerd for Kubernetes images, separate from the Docker Engine that holds ESI. Before deployment, verify the workloads' image pull policies; importing into Docker alone would not have made them available to K3s.

The SAS v_076 helper runs Docker and mounts the work directory at `/workspace`. For this host, Docker commands need `sudo -n`; the container should still run as the invoking user's UID/GID so it can access the private work directory. Do not add the account to the `docker` group as a shortcut; Docker daemon access is effectively root-equivalent. The approved direct invocation used for ESI configuration initialization was:

```bash
ESI_IMAGE='cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-standalone-installer:1.28.1-20261209.1796829795668'
ESI_WORK_DIR='/home/alexbashiot/work/sas-esp-lab/config/esp/private'

sudo -n docker run --interactive --rm --tty \
  --env HOME=/workspace \
  --volume "${ESI_WORK_DIR}:/workspace" \
  --user "$(id -u):$(id -g)" \
  "${ESI_IMAGE}" configuration initialize
```

The user ran this command successfully on 2026-12-15. ESI reported `successfully initialized application configuration file`, read `/workspace/sas-esp-esi.yaml`, and generated `deploy/sas-esp-esi-images.yaml`. Credentials are read from the protected YAML, not command-line arguments. The command does not deploy ESP resources to Kubernetes.

## Remaining gates before ESI deployment

1. **Read-only cluster inventory:** the 2026-12-14 inventory and later checks recorded in the NFS plans confirm the node, StorageClasses, test namespace/claims, NFS CSI, Contour, and test route. Repeat a minimal read-only inventory before `workflow run`; do not assume the state has remained unchanged.
2. **RWO validation:** basic `local-path` PVC bind and mounted write/read passed. The test PVC/PV remain present. Pod-recreation persistence and behavior for SAS's actual PostgreSQL claim remain unverified.
3. **RWX implementation and test:** the loopback NFS server, NFS CSI path, `nfs-rwx-test` PVC, and two-pod cross-read passed. The test resources/data remain present. SAS workload UID/permissions, ESI claim compatibility, and pod-recreation persistence remain unverified.
4. **Ingress inputs:** FQDN `espone.test` is selected; validate the name-resolution approach. Generate/store the matching certificate and create its TLS Secret only under separate approval. The SAS guide places the certificate-secret creation in post-deployment tasks for this topology; validate the intended sequence against the selected ESI build before exposing the deployment.
5. **Tool inventory:** verify `docker`, K3s kubectl access, `yq` (Mike Farah implementation), and `mirrormgr`. Mirror Manager v0.41.0 is available; `yq` remains outstanding. The v_076 guide lists these tools as requirements.
6. **ESI image resolution and transfer:** completed. The selected ESI image was pulled/exported on the SAS-internal PC, transferred into the Git-ignored project folder, and loaded into Docker after approval. Its archive SHA-256 and Docker image digest are recorded above. ESI workload images are separate and must be planned for K3s containerd after ESI generates its image manifest.
7. **Configuration initialization:** completed successfully on 2026-12-15 after earlier 401/502 API responses. ESI wrote initialized configuration and `deploy/sas-esp-esi-images.yaml` into the protected work directory.
8. **Workload image availability:** completed 2026-12-16. All nine archives were transferred with matching source/target checksums (user-confirmed), imported into K3s containerd namespace `k8s.io`, and verified by exact reference and `linux/amd64` platform. See the execution record below. Review workload image pull policies before proceeding.
9. **Deployment:** `workflow run` creates/modifies Kubernetes resources and may download workload images. It remains a separate approval gate after reviewing the initialized config, image availability, storage inputs, and ingress/TLS sequence.

The exact own-cluster configuration and command procedures are in the user-supplied v_076 guide. The guide's general host assumptions say RHEL 8; the project accepts Oracle Linux 9.5, but the guide does not establish explicit SAS certification of OL 9.5 under WSL2.

## Next proposed action: final ESI deployment preflight

Read-only cluster and Orders API DNS/TLS preflight passed. After earlier 401 and 502 responses, the user ran `configuration initialize` successfully at 2026-12-15 19:50:59. ESI emitted `successfully initialized application configuration file` and identified `/workspace/sas-esp-esi.yaml` as its config. The generated `deploy/sas-esp-esi-images.yaml` is mode 0600, 1120 bytes, and lists nine workload images; all are present in K3s containerd `k8s.io`. Later checks closed the pre-deployment preparation items: the ESI-generated `tlsMode: full-stack` is left unchanged because v_076 documents its Linkerd behavior for Azure only and does not specify a BYOC override; `yq` v4.54.3 is installed locally; and the user confirmed Windows resolves `espone.test` to `172.18.202.179` (HTTPS still needs post-deployment validation). All nine workload tags are versioned, so omitted pull policies default to `IfNotPresent`; verify actual Pod specs after deployment. The `esp-lab` namespace and TLS Secret are absent, as expected before `workflow run`; create the Contour TLS Secret after deployment as directed by SAS. The cluster, storage smoke tests, ESI config/manifest, and image import are ready for deployment. `workflow run` remains gated on separate explicit approval.

## Workload image import into K3s containerd — 2026-12-16

After explicit user approval, the nine transferred workload archives were imported (the ESI installer archive was not part of this import):

```bash
for archive in \
  config/mirrormgr/keycloak-26.8.2-linux-amd64.tar \
  config/mirrormgr/oauth2-proxy-v7.15.6-linux-amd64.tar \
  config/mirrormgr/postgres-16.16-linux-amd64.tar \
  config/mirrormgr/sas-esp-operator-10.756.10-linux-amd64.tar \
  config/mirrormgr/sas-event-stream-manager-app-7.78.98-linux-amd64.tar \
  config/mirrormgr/sas-event-stream-processing-metering-app-10.778.42-linux-amd64.tar \
  config/mirrormgr/sas-event-stream-processing-server-app-10.778.37-linux-amd64.tar \
  'config/mirrormgr/sas-event-stream-processing-studio-app:7.78.102-linux-amd64.tar' \
  config/mirrormgr/sas-iot-keycloak-theme-1.3.15-linux-amd64.tar
do
  sudo -n /usr/local/bin/k3s ctr -n k8s.io images import "$archive" || exit 1
done
sudo -n /usr/local/bin/k3s ctr -n k8s.io images list
sudo -n /usr/local/bin/k3s ctr -n k8s.io images list | rg 'quay.io/keycloak/keycloak:26.8.2|quay.io/oauth2-proxy/oauth2-proxy:v7.15.6|docker.io/library/postgres:16.16-alpine3.24|sas-esp-operator:10.756.10-20261127.1795795999974|sas-event-stream-manager-app:7.78.98-20261210.1796896132598|sas-event-stream-processing-metering-app:10.778.42-20261210.1796893963636|sas-event-stream-processing-server-app:10.778.37-20261203.1796259043565|sas-event-stream-processing-studio-app:7.78.102-20261210.1796896276352|sas-iot-keycloak-theme:1.3.15-20261201.1796136095097'
```

The import command completed with exit code 0. A follow-up read-only `sudo -n /usr/local/bin/k3s ctr -n k8s.io images list` filtered to all nine expected references returned each exact tag and reported `linux/amd64`. The Postgres archive used short Docker name `postgres:16.16-alpine3.24`; containerd lists its normalized reference as `docker.io/library/postgres:16.16-alpine3.24`, matching the ESI manifest. The registry/image manifest digests are shown in the containerd output; they are not the SHA-256 checksums of the transferred tar archives. No Kubernetes resources were created and `workflow run` was not run.

## Final ESI pre-deployment check — 2026-12-16

The private ESI YAML parsed successfully with PyYAML. A selective read printed only non-secret fields: `deployment.domainName=espone.test`, namespace `esp-lab`, RWO class `local-path`, RWX class `nfs-rwx-test`, Contour, TLS secret name `sas-esp-tls`, provider `byoc`, order `0BZQNW`, cadence `lts/2026.09`, and `infrastructure.tlsMode=full-stack`. Secret values were redacted and not printed. The `tlsMode` value was absent from all three pre-initialization YAML snapshots; the own-cluster sample in the supplied PDF omits it, and the guide documents the field under its Azure-only Linkerd section. The guide also says initialization populates derived/default values. Treat this as an ESI-generated default; do not edit it or infer that Linkerd will deploy for BYOC. No BYOC-specific `tlsMode` behavior or override is documented in v_076. References: [SAS ESI guide v_076, “Configure the Linkerd Service Mesh (Microsoft Azure Only)” and BYOC procedure](https://documentation.sas.com/api/collections/espcdc/v_076/docsets/espex/content/espex.pdf?locale=en), [Kubernetes image pull policy defaults](https://kubernetes.io/docs/concepts/containers/images/).

The matching guide sections were checked with `pdftotext -layout docs/espex.pdf - | rg -n -i -C 6 'Add a TLS Certificate Secret for the Ingress|kubectl create secret tls|ingressTLSSecretName'` and `pdftotext -layout docs/espex.pdf - | rg -n -i -C 3 'tlsMode|domainName|ingressTLSSecretName|TLS secret|certificate secret|Contour'`.

The non-secret configuration fields were queried with:

```bash
python3 - <<'PY'
from pathlib import Path
import yaml
c = yaml.safe_load(Path('config/esp/private/sas-esp-esi.yaml').read_text())
for p in ('deployment.domainName','deployment.namespace','deployment.postgres.storageClassName',
          'deployment.project.storageClassName','infrastructure.ingressController',
          'infrastructure.ingressTLSSecretName','infrastructure.providerName',
          'infrastructure.resourcePrefix','infrastructure.tlsMode','order.orderNumber',
          'order.cadence.name','order.cadence.version'):
    v = c
    try:
        for part in p.split('.'): v = v[part]
        print(f'{p}={v}')
    except (KeyError, TypeError):
        print(f'{p}=<unset>')
PY
```

The recorded `getent ahostsv4 espone.test` check returned exit code `2` with no address in the WSL resolver. On 2026-12-16, the user reported adding a Windows hosts entry mapping `espone.test` to `172.18.202.179`; Windows `ping` resolved the name and received four replies. This confirms Windows name resolution and ICMP reachability, but not HTTPS/Contour routing or certificate validity. After deployment and TLS Secret creation, run `curl.exe -v https://espone.test/` from Windows to validate the actual hostname, route, and TLS chain. No Windows or WSL DNS/hosts configuration was changed by the agent.

Approved read-only cluster checks:

```bash
sudo -n /usr/local/bin/k3s kubectl get nodes -o wide
sudo -n /usr/local/bin/k3s kubectl get storageclass -o wide
sudo -n /usr/local/bin/k3s kubectl get namespaces
sudo -n /usr/local/bin/k3s kubectl -n projectcontour get pods,svc -o wide
sudo -n /usr/local/bin/k3s kubectl -n esp-lab get pods,svc,pvc
```

Results at the time of this check: node `espone` is `Ready` on K3s `v1.36.7+k3s1`; `local-path` and `nfs-rwx-test` StorageClasses exist; Contour and Envoy pods are currently Running/Ready and their services are present. The `esp-lab` namespace does not exist yet, and therefore has no ESP pods/services/PVCs or TLS Secret. This is consistent with `workflow run` not having been executed. Contour/Envoy pods show historical restarts but are currently healthy. `yq` was not yet installed when this check was recorded. The nine image references are version-tagged, so Kubernetes' default policy is `IfNotPresent` when ESI does not set an explicit policy; verify actual policies from deployed Pod specs. No ESI workflow or Kubernetes resource change was performed during this check.

## yq installation update — 2026-12-16

After explicit user approval, downloaded the Mike Farah `yq` v4.54.3 Linux amd64 binary into the Git-ignored project-local `config/mirrormgr/bin/` directory. Verified its SHA-256 (`129534601871538efe0ba4c5e62a34fb1d5f469bcb975c4fddeb467d82974973`) against the release digest, made the binary executable, and added the local `yq` symlink. `config/mirrormgr/bin/yq --version` returned `yq ... version v4.54.3`. No OS package or system path was changed. The `yq` prerequisite is satisfied.

## Disk usage check — 2026-12-16

At the user's request, read-only checks ran `sudo -n docker system df -v` and `sudo -n du -sh /var/lib/docker /var/lib/rancher/k3s`. Docker reported one ESI installer image of 945 MB, no containers, no local volumes, and no build cache. Directory totals were 232 KB for `/var/lib/docker` and 21 GB for `/var/lib/rancher/k3s`. The project-local `config/mirrormgr/` directory is 7.4 GB, mostly transferred image archives (largest: SAS ESP server image tar, about 5.2 GB). These measured items total about 29.3 GB and plausibly explain a roughly 31 GB decrease in host free space; K3s subdirectory contents were not yet broken down. No data was removed.

## Commands run during this preparation

On 2026-12-15, read-only preparation checks used targeted `rg` across ESI/architecture docs, `find config/esp ...`, `unzip -Z1 docs/SASViyaV4_0BZQNW_lts_2026.09_20261204.1796421930386_multipleAssets_1796567381009.zip | rg -i 'licen|jwt'` and `unzip -Z1 config/mirrormgr/private/SASViyaV4_0BZQNW_certs.zip | rg -i 'licen|jwt'` (filenames only; no credential contents read), `stat -c ... /etc/rancher/k3s/k3s.yaml`, and `test -r /etc/rancher/k3s/k3s.yaml` (not readable by the current user). The license was copied without displaying its contents using `unzip -p docs/SASViyaV4_0BZQNW_lts_2026.09_20261204.1796421930386_multipleAssets_1796567381009.zip SASViyaV4_0BZQNW_lts_2026.09_license_1796567372201.jwt > config/esp/private/order/license.jwt`; `umask 077`, `mkdir -p`, `chmod 700`, and `chmod 600` created the private workspace and protected the license/config. With explicit user approval, `sudo -n install -o alexbashiot -g alexbashiot -m 600 /etc/rancher/k3s/k3s.yaml config/esp/private/kubeconfig.yaml` copied the kubeconfig; `stat -c '%a %U:%G %s %n' config/esp/private/kubeconfig.yaml` verified mode/owner/size without reading content. `git check-ignore -v` confirmed the private path is ignored; `git diff --check -- .gitignore docs/esi-preparation.md` passed. On the follow-up, `sed -n` reviewed only nonsecret ESI preparation documentation; the user reported entering Orders API credentials. The credential file was not read. Official SAS Developer Portal authentication and Orders API overview pages were consulted for the app-registration steps. By user choice, `deployment.namespace` and `infrastructure.resourcePrefix` were set to `esp-lab`. The approved read-only preflight ran `getent ahosts api.apiproxy.sas.com`, the anonymous `curl` request above, `sudo -n /usr/local/bin/k3s kubectl get nodes -o wide`, and `sudo -n /usr/local/bin/k3s kubectl get storageclass -o wide`. DNS/HTTPS succeeded outside the restricted sandbox; cluster state matched expected candidates. `id -u` and `id -g` returned `1000` for the Docker invocation template. No ESI command/workflow was run. Prior image archive checks and the approved `sudo -n docker image load`/`docker image ls --digests` commands are recorded earlier in this file. Earlier approved cluster and NFS commands remain recorded in [NFS preflight/test](nfs-csi-stage-plan.md) and [NFS plan](nfs-rwx-plan.md).
On 2026-12-15, read-only preparation checks used targeted `rg` across ESI/architecture docs, `find config/esp ...`, `unzip -Z1 docs/SASViyaV4_0BZQNW_lts_2026.09_20261204.1796421930386_multipleAssets_1796567381009.zip | rg -i 'licen|jwt'` and `unzip -Z1 config/mirrormgr/private/SASViyaV4_0BZQNW_certs.zip | rg -i 'licen|jwt'` (filenames only; no credential contents read), `stat -c ... /etc/rancher/k3s/k3s.yaml`, and `test -r /etc/rancher/k3s/k3s.yaml` (not readable by the current user). The license was copied without displaying its contents using `unzip -p docs/SASViyaV4_0BZQNW_lts_2026.09_20261204.1796421930386_multipleAssets_1796567381009.zip SASViyaV4_0BZQNW_lts_2026.09_license_1796567372201.jwt > config/esp/private/order/license.jwt`; `umask 077`, `mkdir -p`, `chmod 700`, and `chmod 600` created the private workspace and protected the license/config. With explicit user approval, `sudo -n install -o alexbashiot -g alexbashiot -m 600 /etc/rancher/k3s/k3s.yaml config/esp/private/kubeconfig.yaml` copied the kubeconfig; `stat -c '%a %U:%G %s %n' config/esp/private/kubeconfig.yaml` verified mode/owner/size without reading content. `git check-ignore -v` confirmed the private path is ignored; `git diff --check -- .gitignore docs/esi-preparation.md` passed. On the follow-up, `sed -n` reviewed only nonsecret ESI preparation documentation; the user reported entering Orders API credentials. The credential file was not read. Official SAS Developer Portal authentication and Orders API overview pages were consulted for the app-registration steps. By user choice, `deployment.namespace` and `infrastructure.resourcePrefix` were set to `esp-lab`. The approved read-only preflight ran `getent ahosts api.apiproxy.sas.com`, the anonymous `curl` request above, `sudo -n /usr/local/bin/k3s kubectl get nodes -o wide`, and `sudo -n /usr/local/bin/k3s kubectl get storageclass -o wide`. DNS/HTTPS succeeded outside the restricted sandbox; cluster state matched expected candidates. `id -u` and `id -g` returned `1000` for the Docker invocation template. First-initialization approval covered `cp -p config/esp/private/sas-esp-esi.yaml config/esp/private/sas-esp-esi.yaml.pre-init` and a Docker invocation. Before the retry, `test ! -e config/esp/private/sas-esp-esi.yaml.pre-retry-20261215` and `cp -p config/esp/private/sas-esp-esi.yaml config/esp/private/sas-esp-esi.yaml.pre-retry-20261215` preserved the then-current YAML. The first corrected run failed with `401 Unauthorized` at the Orders API deployment-assets request. The user then explicitly requested a second test with the current configuration; `sudo -n docker run --rm --env HOME=/workspace --volume /home/alexbashiot/work/sas-esp-lab/config/esp/private:/workspace --user 1000:1000 cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-standalone-installer:1.28.1-20261209.1796829795668 configuration initialize` returned the same 401. Read-only inspection used `find config/esp/private -maxdepth 3 -type f -printf '%P %m %s bytes\n' | sort`, `test -e`, `cmp -s` (YAML matches the pre-retry snapshot), and `git diff --check`. It showed a mode-0400 `secret.aes256.key`, no generated image manifest, and unchanged YAML; no credential values were printed/read. `workflow run` was not executed. Earlier approved cluster and NFS commands remain recorded in [NFS preflight/test](nfs-csi-stage-plan.md) and [NFS plan](nfs-rwx-plan.md).

An ESI `configuration initialize` retry on 2026-12-15 returned HTTP 502 Bad Gateway from the Orders API deployment-assets request. This was later superseded: the user then reported a successful manual `configuration initialize` at 2026-12-15 19:50:59, which logged `successfully initialized application configuration file`. On 2026-12-16, a metadata-only `find config/esp/private ...` confirmed `deploy/sas-esp-esi-images.yaml` exists (1120 bytes); its contents and credential values were not printed. `workflow run` has not been executed.

## References

- SAS ESP ESI v_076, supplied locally as [`docs/espex.pdf`](espex.pdf), own-Kubernetes-cluster procedure and post-deployment TLS task.
- [SAS ESP Kubernetes/ESI guide v_076](https://documentation.sas.com/doc/en/espcdc/v_076/espex/n1h32i4ez0kadvn1rwbuiaclx2q4.htm#p0ne7aaxz22vcin1q5wbry9v5kky)
- [SAS Viya Orders API overview](https://developer.sas.com/rest-apis/mysas/docs/overview) and [authentication/client credentials](https://developer.sas.com/rest-apis/mysas/docs/getting-started/authentication). The current API base is `https://api.apiproxy.sas.com/mysas`.
- [SAS Viya Install Center](https://support.sas.com/en/documentation/install-center/viya.html) (SAS directs users to the order-specific guide for Mirror Manager download/usage).
- [Mike Farah yq v4.54.3 release](https://github.com/mikefarah/yq/releases/tag/v4.54.3) and [installation instructions](https://github.com/mikefarah/yq#install). Installed locally after approval; the directory is Git-ignored.
- [CVE-2026-99362 Linux kernel announcement](https://lists.openwall.net/linux-cve-announce/2026/11/19/36), [Red Hat mitigation details](https://access.redhat.com/security/cve/cve-2026-99362), and [Microsoft WSL kernel releases](https://github.com/microsoft/WSL2-Linux-Kernel/releases).
- [Oracle Linux 9 NFS server configuration](https://docs.oracle.com/en/operating-systems/oracle-linux/9/nfs/configuring-nfs-server.html) and [NFS CSI driver requirements](https://github.com/kubernetes-csi/csi-driver-nfs).
