# Contour installation and validation plan

Updated: 2026-12-07. Contour/Envoy installed after explicit user approval. HTTP route, TLS for the SAS FQDN, and WSL/Windows reachability are not yet validated.

## Selected release

**Installed: Contour v1.33.8.** At selection time it was the latest stable release shown by the official Contour release page; it includes fixes for three security advisories, updates Envoy to v1.38.9, and is tested with Kubernetes 1.35–1.37. This covers K3s Kubernetes v1.36.7. SAS Viya LTS 2026.09 requires Contour 1.33.0 or later and Kubernetes 1.34.x–1.36.x, so the selected versions meet both published version constraints. The ESP ESI v_076 guide requires user-provided Contour and a TLS secret, but publishes no ESI-specific Contour/Kubernetes compatibility matrix. This is the general SAS compatibility baseline, not separate SAS certification of this WSL2 lab.

Recheck the release, compatibility, security notes, exact manifest, and SAS requirements at approval time. Do not silently advance the version pin.

## Current cluster facts and assumptions

- Confirmed during installation: node `espone` is Ready on K3s `v1.36.7+k3s1`; bundled Traefik is disabled; ServiceLB remains enabled; local-path is the default StorageClass. Contour and Envoy pods are now running.
- Confirmed during installation: K3s containerd pulled the Contour and Envoy images successfully. The system reports about 950G free on the Linux root filesystem containing K3s data. Not yet verified: application-level DNS/service routing and whether Envoy hostPorts 80/443 are reachable from WSL/Windows clients.
- The versioned official quickstart manifest `https://projectcontour.io/quickstart/v1.33.8/contour.yaml` is saved as [`config/contour/contour-v1.33.8.yaml`](../config/contour/contour-v1.33.8.yaml). SHA-256: `5738381ac751bf5983c6125f6ee0489b2e2ab2b8bf732c7de409476f3b103696`. Its image references are Contour `ghcr.io/projectcontour/contour:v1.33.8` and Envoy `docker.io/envoyproxy/envoy:distroless-v1.38.9`.
- **K3s port conflict found:** the upstream Envoy DaemonSet declares `hostPort: 80` and `hostPort: 443`, while its Service is `type: LoadBalancer` on those same ports. K3s ServiceLB creates helper pods that also claim the Service ports through hostPort; K3s documents that these pods only schedule on nodes where the host ports are available. On this single node, the upstream default therefore risks an unschedulable ServiceLB pod. The prepared Kustomize overlay in [`config/contour/`](../config/contour/kustomization.yaml) patches only `projectcontour/envoy` Service to `ClusterIP`, removes its LoadBalancer-only traffic policy/cloud annotation, and leaves Envoy's host ports 80/443 as the external entry point. This avoids that ServiceLB collision while leaving ServiceLB enabled for other services. Direct hostPort/WSL reachability still needs runtime validation.
- The fetched upstream manifest contains Namespace, five Contour CRDs, service accounts, ConfigMap, cert-generation Job, Roles/Bindings, ClusterRole/Binding, Contour ClusterIP Service, Envoy LoadBalancer Service, Contour Deployment and Envoy DaemonSet. The applied overlay adjusts the Envoy Service to ClusterIP and removes its LoadBalancer-only traffic policy and AWS annotation. The rendered overlay passed server-side dry-run before installation.
- The cert-generation Job completed and created Contour's internal serving certificates. No SAS FQDN/TLS secret has been created; certificate/key must be provided later via its approved workflow. Never place private key material in this repository or command output.

## Proposed execution sequence (requires separate approval)

### A. Read-only preflight

Use the K3s CLI at its absolute path because sudo's secure path did not include `k3s`. The `kubectl kustomize` command in section B only renders local files and does not contact the cluster:

```bash
sudo -n /usr/local/bin/k3s kubectl version
sudo -n /usr/local/bin/k3s kubectl get nodes -o wide
sudo -n /usr/local/bin/k3s kubectl get pods,svc -A -o wide
sudo -n /usr/local/bin/k3s kubectl get ingressclass,crd
sudo -n /usr/local/bin/k3s kubectl get events -A --sort-by=.lastTimestamp
df -hT / /var/lib/rancher/k3s
```

Completed under user approval. The API server and client were v1.36.7; node `espone` was Ready; CoreDNS, local-path-provisioner, and metrics-server were Running; there was no IngressClass or Contour CRD; no recent events were returned; and the Linux root filesystem had 950G available.

### B. Review the pinned manifest and overlay

```bash
sha256sum config/contour/contour-v1.33.8.yaml
rg -n '^(kind:|  name:|  namespace:|  type:)|image:|hostPort:' \
  config/contour/contour-v1.33.8.yaml
/usr/local/bin/k3s kubectl kustomize config/contour/
```

The upstream file is already retrieved and its SHA-256 recorded above. Review its complete contents and the rendered overlay: namespace, cluster-scoped resources, service ports/types, host ports, image names/tags, and replicas. Confirm the rendered Envoy Service is `ClusterIP`, has no `externalTrafficPolicy` or AWS LoadBalancer annotation, and the Envoy DaemonSet retains hostPorts 80/443. Do not apply a manifest whose digest or rendered resources differ from the reviewed version. Image pulls from GHCR/Docker Hub require outbound network access and may consume disk.

### C. Server-side validation and install gate

**Completed 2026-12-07 under user approval.** The first full-overlay server-side dry-run validated the Namespace, five Contour CRDs, ClusterRole, and ClusterRoleBinding, then failed on namespaced resources because `projectcontour` was not persisted. No objects were persisted by that dry-run.

The user then approved and these commands were run:

```bash
sudo -n /usr/local/bin/k3s kubectl create namespace projectcontour
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -k config/contour/
```

The namespace creation succeeded. The second server-side dry-run then passed for the full overlay: five Contour CRDs, service accounts, Roles/Bindings, ClusterRole/Binding, ConfigMap, both Services, Contour Deployment, Envoy DaemonSet, and cert-generation Job. The API server warned that the namespace lacked `kubectl.kubernetes.io/last-applied-configuration`; because this was server dry-run, that simulated annotation update was not persisted. At that point, before the separately approved installation below, no Contour CRD, pod, service, or workload had been persisted.

**Installation completed 2026-12-07 under explicit user approval.** Exact command:

```bash
sudo -n /usr/local/bin/k3s kubectl apply -k config/contour/
```

The command created the resources listed above, including the `projectcontour` CRDs/RBAC, Contour Deployment, Envoy DaemonSet using hostPorts 80/443, cert-generation Job, and Envoy ClusterIP Service. K3s containerd pulled Contour v1.33.8 and Envoy v1.38.9 images from GHCR and Docker Hub. The apply also added `kubectl.kubernetes.io/last-applied-configuration` to the namespace. No Helm, separate Gateway API/provisioner, or `--prune` was used.

Residual risks: cluster-wide CRDs/RBAC are present; Envoy exposes ports 80/443 on the WSL node; WSL/Windows reachability is not yet demonstrated. Rollback requires inventorying the resources created by this manifest and separate approval before deleting workloads, namespace, CRDs, or cluster-scoped RBAC.

### D. Wait and inspect

**Completed 2026-12-07.** Contour rolled out. These read-only commands were run:

```bash
sudo -n /usr/local/bin/k3s kubectl -n projectcontour rollout status \
  deployment/contour --timeout=180s
sudo -n /usr/local/bin/k3s kubectl -n projectcontour get pods,svc,endpoints \
  -o wide
sudo -n /usr/local/bin/k3s kubectl -n projectcontour get jobs
sudo -n /usr/local/bin/k3s kubectl get crd
sudo -n /usr/local/bin/k3s kubectl -n projectcontour get events --sort-by=.lastTimestamp
sudo -n /usr/local/bin/k3s kubectl -n kube-system get pods -o wide
```

Success criteria: Contour deployment available; all Contour and Envoy pods Ready; no image-pull, scheduling, admission, or repeated restart errors; Envoy Service has ready endpoints; expected CRDs are Established. Exact deployment/service names must be taken from the reviewed manifest rather than assumed if upstream changes naming.

Observed: Deployment `contour` successfully rolled out; both Contour replicas are `1/1 Running`; Envoy DaemonSet pod is `2/2 Running`; cert-generation Job is `Complete 1/1`. Services `contour` and `envoy` are ClusterIP; both have ready endpoints. The five Contour CRDs are present. No ServiceLB helper pod was created for Envoy because its service is ClusterIP. Events showed transient certificate-mount failures before the certgen Job completed and short initial Contour readiness failures; current pods are Ready, with zero restarts. The Endpoints API query emitted a Kubernetes deprecation warning; it did not affect the results.

Not tested: an application Ingress/HTTPProxy route, TLS with the intended SAS FQDN, or HTTP/HTTPS reachability from the WSL host or Windows. These need a separately approved test workload/route and network-validation step.

### E. Validate an HTTP route and WSL exposure

After the user separately approves creating a disposable test workload and route, deploy a minimal echo/httpbin backend and a Contour `Ingress` or `HTTPProxy` using the API/schema documented for v1.33.8. Pin test image tags. Verify backend endpoints, Contour acceptance/status, and successful HTTP response through Envoy from inside the WSL distro. Then inspect the Envoy ClusterIP Service, Envoy hostPort listeners, and K3s ServiceLB pods to confirm the conflict is avoided. Test Windows-to-WSL access only after recording the current WSL address and confirming port 80/443 exposure is intended; this test opens no new firewall rule by itself, but may be affected by existing firewall/network policy. Do not change Windows hosts or firewall during this stage.

For eventual SAS ingress, validate the ESI-required FQDN and TLS Secret separately. Use the proposed `espone.test` name only if still accepted and ensure the certificate SAN matches it. Do not commit certificate or key files.

## Rollback and operational risk

- The upstream manifest created cluster-scoped CRDs/RBAC as well as namespaced workloads. Removing only the `projectcontour` namespace would not necessarily remove CRDs or every cluster-scoped object. Do not run `kubectl delete`, `helm uninstall`, or delete CRDs as an automatic rollback.
- If installation must be reversed, first inventory exactly what the pinned manifest created and compare it to the preflight snapshot. Prepare a resource-by-resource cleanup plan and request approval before deletion. Removing Envoy will interrupt ingress traffic.
- If deployment fails, gather read-only status, events, descriptions, and logs; do not make guessed changes to K3s firewall, ServiceLB, CNI, or Windows networking.

## Commands executed while preparing this plan

Commands executed during preparation and approved checks:

```bash
cat AGENTS.md
rg -n "Contour|Stage 4|ingress|K3s" docs README.md config
curl -fsSLo docs/contour-v1.33.8.yaml https://projectcontour.io/quickstart/v1.33.8/contour.yaml
sha256sum config/contour/contour-v1.33.8.yaml
wc -l -c config/contour/contour-v1.33.8.yaml
rg -n '^(kind:|  name:|  namespace:|  type:)|image:|hostPort:' config/contour/contour-v1.33.8.yaml
sed -n '9320,9370p' config/contour/contour-v1.33.8.yaml
sed -n '9460,9555p' config/contour/contour-v1.33.8.yaml
/usr/local/bin/k3s kubectl kustomize config/contour/
sudo -n /usr/local/bin/k3s kubectl version
sudo -n /usr/local/bin/k3s kubectl get nodes -o wide
sudo -n /usr/local/bin/k3s kubectl get pods,svc -A -o wide
sudo -n /usr/local/bin/k3s kubectl get ingressclass,crd
sudo -n /usr/local/bin/k3s kubectl get events -A --sort-by=.lastTimestamp
df -hT / /var/lib/rancher/k3s
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -k config/contour/
sudo -n /usr/local/bin/k3s kubectl create namespace projectcontour
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -k config/contour/
sudo -n /usr/local/bin/k3s kubectl apply -k config/contour/
sudo -n /usr/local/bin/k3s kubectl -n projectcontour rollout status deployment/contour --timeout=180s
sudo -n /usr/local/bin/k3s kubectl -n projectcontour get pods,svc,endpoints -o wide
sudo -n /usr/local/bin/k3s kubectl -n projectcontour get jobs
sudo -n /usr/local/bin/k3s kubectl get crd
sudo -n /usr/local/bin/k3s kubectl -n projectcontour get events --sort-by=.lastTimestamp
sudo -n /usr/local/bin/k3s kubectl -n kube-system get pods -o wide
git diff --check
```

The first `curl` attempt could not resolve DNS in the restricted environment; the same read-only public download command succeeded after network access was approved. The first Kustomize render rejected a manifest outside the overlay directory; after moving it into `config/contour/`, local rendering succeeded. K3s emitted a warning that the unprivileged user cannot read `/etc/rancher/k3s/k3s.yaml`, but local rendering completed.

Approved preflight results: API server and client are K3s v1.36.7; node `espone` is Ready; CoreDNS, local-path-provisioner, and metrics-server are Running; no IngressClass or Contour CRDs are installed; no recent events were returned. `df -hT` reported 950G available on the Linux root filesystem containing `/var/lib/rancher/k3s`.

The first approved server dry-run returned success messages for the Namespace, five Contour CRDs, ClusterRole and ClusterRoleBinding, then exit code 1 with `namespaces "projectcontour" not found` for namespaced objects. After separately approved creation of the namespace, the repeated full-overlay server dry-run completed with exit code 0. Its warning about the missing last-applied annotation described a simulated patch only. The user then separately approved and ran the install command. Contour and Envoy images were pulled successfully. Final checks show all Contour/Envoy workloads Ready/Complete, ready Service endpoints, five Contour CRDs, and no ServiceLB helper pod for Envoy. Event history contained transient missing-certificate mounts before certgen completed and initial readiness-probe failures; these resolved. No test route or SAS FQDN TLS secret was created. Web research opened the official Contour compatibility matrix, release page, getting-started guide, tagging policy, K3s networking documentation, and SAS Viya 2026.09 operations notes.

## References

- [Contour v1.33.8 release and Kubernetes compatibility](https://github.com/projectcontour/contour/releases/tag/v1.33.8)
- [Contour compatibility matrix](https://projectcontour.io/resources/compatibility-matrix/)
- [Contour Getting Started](https://projectcontour.io/getting-started/)
- [Contour tagging policy](https://projectcontour.io/resources/tagging/)
- [Contour upgrading guide and versioned quickstart path](https://projectcontour.io/resources/upgrading/)
- [K3s ServiceLB behavior and hostPort scheduling](https://docs.k3s.io/networking/networking-services)
- [SAS Viya LTS 2026.09 What's New](https://documentation.sas.com/api/collections/sasadmincdc/v_060/docsets/itopswn/content/itopswn.pdf?locale=en)
- Project-specific [ESI v_076 guide](espex.pdf) and [K3s installation record](k3s-installation.md)
