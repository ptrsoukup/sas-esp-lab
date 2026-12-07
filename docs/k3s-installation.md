# K3s installation record

Updated: 2026-12-07. K3s v1.36.7+k3s1 is installed in Oracle Linux Server 9.5 WSL2. The user authorized K3s installation after selecting this supported Kubernetes 1.36 patch release. No Contour, NFS server, CSI provisioner, SAS images, or ESI workloads were installed.

## Installation settings

- Version: `v1.36.7+k3s1` (Kubernetes `v1.36.7`). The earlier proposed `v1.34.6+k3s1` was not installed because Kubernetes 1.34 reached end of life on 2026-10-27. The user selected v1.36.7 instead.
- Node name: `espone`. The OS hostname remains `DESKTOP-T5C0H21`; the K3s node name is set independently.
- Runtime: K3s bundled containerd; reported runtime `containerd://2.3.7-k3s1.36`.
- Traefik: disabled with `--disable=traefik`.
- ServiceLB and local-path: left enabled at K3s defaults. No LoadBalancer service has exercised ServiceLB yet.
- Host IPv4 forwarding was already set to `1` and persisted in `/etc/sysctl.d/90-k3s.conf` under the separately approved A change.

## Commands executed

Pre-install checks confirmed `sudo -n id -u` returned `0`, K3s was absent, Docker was active, IPv4 forwarding was `1`, and the target was Oracle Linux Server 9.5 x86_64.

The official K3s installer was downloaded and then run with the pinned release and options:

```bash
curl -fsSL https://get.k3s.io -o /tmp/k3s-install.sh
sudo env INSTALL_K3S_VERSION='v1.36.7+k3s1' INSTALL_K3S_EXEC='server --node-name espone --disable=traefik' sh /tmp/k3s-install.sh
```

The installer downloaded the release hash and binary and reported that binary verification succeeded. It installed `k3s-selinux-1.6-1.el9.noarch`, created the service unit and enabled it. The first run stopped at the SELinux label step before creating a service.

Read-only diagnosis showed `getenforce` reports `Disabled`, while `/etc/selinux/config` contains `SELINUX=enforcing`. `container-selinux` and `k3s-selinux` packages are installed, but the installer could not apply the SELinux file label. The official K3s installer documents `INSTALL_K3S_SELINUX_WARN=true` to continue with a warning when the SELinux policy check fails. The same pinned installation was rerun with that option:

```bash
sudo env INSTALL_K3S_VERSION='v1.36.7+k3s1' INSTALL_K3S_EXEC='server --node-name espone --disable=traefik' INSTALL_K3S_SELINUX_WARN=true sh /tmp/k3s-install.sh
```

This did not change SELinux configuration or enforcement. The host currently has SELinux disabled, so `/usr/local/bin/k3s` has no SELinux label. If SELinux is enabled later, revisit the policy and label setup before relying on enforcement.

## Validation results

| Check | Result |
|---|---|
| `k3s --version` | `v1.36.7+k3s1` |
| `k3s.service` | enabled and active |
| Effective service command | `/usr/local/bin/k3s server --node-name espone --disable=traefik` |
| Kubernetes node | `espone` is `Ready`, role `control-plane`, version `v1.36.7+k3s1` |
| Container runtime | `containerd://2.3.7-k3s1.36` |
| System pods | CoreDNS, local-path-provisioner, and metrics-server are all `Running` and ready |
| StorageClass | `local-path` exists and is default; provisioner `rancher.io/local-path`; reclaim policy `Delete`; binding mode `WaitForFirstConsumer` |
| Traefik | No Traefik pods or services found in `kubectl get pods,svc -A` |
| CNI | The node is Ready and system pods are running; K3s logs show Flannel initialized. Application-level network traffic remains to be validated. |

The default `sudo` secure path did not find `k3s` by bare command name in one check. Use its absolute path for root-mediated kubectl commands:

```bash
sudo /usr/local/bin/k3s kubectl get nodes
sudo /usr/local/bin/k3s kubectl get pods -A
sudo /usr/local/bin/k3s kubectl get storageclass
```

## Changes and remaining gates

The installer created `/usr/local/bin/k3s`, symlinks for `kubectl` and `crictl`, `/usr/local/bin/k3s-killall.sh`, `/usr/local/bin/k3s-uninstall.sh`, `/etc/systemd/system/k3s.service`, `/etc/systemd/system/k3s.service.env`, K3s runtime/state under `/var/lib/rancher/k3s`, and a Rancher K3s DNF repository. K3s downloaded its packaged Kubernetes component images; no SAS images were downloaded.

Do not run `/usr/local/bin/k3s-uninstall.sh` as a routine rollback: it removes the K3s installation and cluster state. Any uninstall or deletion of cluster resources requires separate approval. There is no existing application cluster data to preserve beyond the newly created K3s state, but it contains generated certificates and credentials and must not be copied into the repository.

Contour v1.33.8 and Envoy v1.38.9 were subsequently installed under separate user approval. See [`contour-installation-plan.md`](contour-installation-plan.md) for the exact command and validation results. Next, validate an approved test route and WSL/Windows reachability, then configure the selected in-distro NFS server and NFS CSI RWX storage. These remain separate stages and require approval before further cluster or OS changes.

## References

- [K3s quick start](https://docs.k3s.io/quick-start)
- [K3s installation configuration](https://docs.k3s.io/installation/configuration)
- [K3s SELinux installer options](https://docs.k3s.io/advanced#selinux-support)
- [K3s packaged components](https://docs.k3s.io/installation/packaged-components)
- [Kubernetes 1.36 patch support](https://kubernetes.io/releases/1.36/)
