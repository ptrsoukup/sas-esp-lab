# Temporary Contour route test plan

Status: deployed and validated on 2026-12-07 from both WSL and Windows. The temporary namespace, Deployment, Service, and HTTPProxy are present. The pinned image is available to containerd; whether it was pulled during this deployment or was already cached was not recorded.

## Test design

The proposed temporary namespace is `contour-test`, defined separately in [`config/contour/test-namespace.yaml`](../config/contour/test-namespace.yaml). The namespaced manifest at [`config/contour/test-route.yaml`](../config/contour/test-route.yaml) contains:

- one `hashicorp/http-echo` Deployment replica and ClusterIP Service on port 5678;
- a root Contour `HTTPProxy` for `contour-test.espone.test`, class `contour`, routing `/` to that Service;
- no TLS secret, PV/PVC, LoadBalancer Service, IngressClass, DNS entry, or Windows hosts change.

The backend image is pinned to Docker Hub's multi-platform index digest `sha256:fcb75f691c8b0414d670ae570240cbf95502cc18a9ba57e982ecac589760a186`. Docker Hub lists `linux/amd64` and `linux/arm64` variants for `hashicorp/http-echo:1.0.0`; its documented default listener is 5678, and its `-listen` and `-text` flags are documented. This test is intentionally a small HTTP-only smoke test. It does not validate TLS, SAS's hostname/certificate setup, sustained traffic, or production performance.

`HTTPProxy.spec.ingressClassName: contour` matches Contour's default class name in v1.33.8. No `IngressClass` object is required by this test resource.

## Deployment and verification procedure

Precheck the cluster and current node IP:

```bash
sudo -n /usr/local/bin/k3s kubectl get nodes -o wide
sudo -n /usr/local/bin/k3s kubectl get namespace contour-test
```

Review the current `INTERNAL-IP`. Stop if `contour-test` already exists; inspect it and do not overwrite or delete existing content. If absent, the staged sequence is:

```bash
sudo -n /usr/local/bin/k3s kubectl apply \
  -f config/contour/test-namespace.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server \
  -f config/contour/test-route.yaml
sudo -n /usr/local/bin/k3s kubectl apply \
  -f config/contour/test-route.yaml
```

Namespace creation is a cluster mutation; the following server dry-run validates the namespaced resources against the live API without persisting them. The final apply creates the Deployment, Service, and HTTPProxy. Do not proceed after any dry-run error. Creating the namespace separately also avoids the API-server behavior where a namespace in a multi-document dry-run is not persisted for later namespaced documents.

Wait for the backend and inspect the route status:

```bash
sudo -n /usr/local/bin/k3s kubectl -n contour-test rollout status \
  deployment/echo --timeout=120s
sudo -n /usr/local/bin/k3s kubectl -n contour-test get pods,svc,endpoints
sudo -n /usr/local/bin/k3s kubectl -n contour-test describe httpproxy echo
```

Success criteria: the `echo` pod is Ready, the Service has a ready endpoint, and the HTTPProxy status reports it is valid/accepted with no unresolved service references. Confirm host routing from inside WSL using the node's current `INTERNAL-IP` from the first command:

```bash
curl --fail --show-error --silent \
  --resolve contour-test.espone.test:80:<CURRENT_WSL_NODE_IP> \
  http://contour-test.espone.test/
```

Expected response body: `contour-route-ok`. This sends one HTTP request to the WSL node's existing port 80 listener. It does not edit firewall rules, DNS, or Windows hosts. Do not substitute the historical node address without checking the current one.

Test Windows-to-WSL access from PowerShell without changing DNS or the Windows hosts file. Use the current node IP:

```powershell
curl.exe --fail --show-error --silent --resolve contour-test.espone.test:80:<CURRENT_WSL_NODE_IP> http://contour-test.espone.test/
```

Expected response: `contour-route-ok`. This sends one HTTP request and makes no persistent Windows or network changes.

## Changes, risks, and cleanup

Applying the manifest creates one namespace, one Deployment, one ClusterIP Service, and one HTTPProxy. It causes K3s containerd to pull the pinned ~4.4 MB `linux/amd64` image from Docker Hub if it is not cached. The HTTPProxy installs a host-based rule in the existing Envoy; the hostname is test-only and the response is fixed text. No external address or new listening port is created.

If the test is approved and later needs cleanup, first inspect the namespace and confirm it contains only these disposable test resources. Removal is a separate destructive operation and requires separate approval:

```bash
sudo -n /usr/local/bin/k3s kubectl delete namespace contour-test
```

Deleting this namespace removes its Deployment, pod, Service, HTTPProxy, and test data. It does not remove Contour, the shared `projectcontour` namespace, or the pulled image. Do not run the cleanup automatically.

## Execution record

The user approved the temporary test deployment on 2026-12-07. The commands below were run from the repository root; the namespace did not exist before deployment:

```bash
sudo -n /usr/local/bin/k3s kubectl get nodes -o wide
sudo -n /usr/local/bin/k3s kubectl get namespace contour-test
sudo -n /usr/local/bin/k3s kubectl apply -f config/contour/test-namespace.yaml
sudo -n /usr/local/bin/k3s kubectl apply --dry-run=server -f config/contour/test-route.yaml
sudo -n /usr/local/bin/k3s kubectl apply -f config/contour/test-route.yaml
sudo -n /usr/local/bin/k3s kubectl -n contour-test rollout status deployment/echo --timeout=120s
sudo -n /usr/local/bin/k3s kubectl -n contour-test get pods,svc,endpoints
sudo -n /usr/local/bin/k3s kubectl -n contour-test describe httpproxy echo
curl --fail --show-error --silent --resolve contour-test.espone.test:80:172.18.202.179 http://contour-test.espone.test/
```

Results: node `espone` was Ready at `172.18.202.179`. The namespace and all three workload/route objects were created; server-side dry-run passed. Deployment `echo` rolled out successfully with pod `1/1 Running`; Service `echo` had endpoint `10.42.0.9:5678`; HTTPProxy condition was `Valid=True` with reason `Valid`. Requests through Envoy from WSL and Windows returned `contour-route-ok`. The first WSL curl attempt inside the restricted execution sandbox could not connect; retrying with approved unsandboxed access succeeded. The first Windows PowerShell attempt failed to create the WSL interop socket inside the sandbox; retrying with approved unsandboxed access succeeded. The Windows request command was `powershell.exe -NoProfile -NonInteractive -Command "curl.exe --fail --show-error --silent --resolve contour-test.espone.test:80:172.18.202.179 http://contour-test.espone.test/"`. `kubectl get endpoints` emitted the Kubernetes v1.33+ deprecation warning; the endpoint was present. No Windows hosts, firewall, DNS, or network settings were changed. TLS and the intended SAS hostname remain untested.

## References

- [Contour v1.33 virtual hosts and HTTPProxy example](https://projectcontour.io/docs/v1.33/config/virtual-hosts/)
- [Contour v1.33.8 default IngressClass name](https://pkg.go.dev/github.com/projectcontour/contour%40v1.33.8/internal/ingressclass)
- [HashiCorp http-echo image usage](https://hub.docker.com/r/hashicorp/http-echo)
- [HashiCorp http-echo 1.0.0 digest and platform details](https://hub.docker.com/layers/hashicorp/http-echo/1.0.0/images/sha256-2c213d6c05a0f68adfe9c7fe1a78a314e5c4fee783e2ee8592d49f10d0c4513f)
