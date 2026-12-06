# SAS order data review

Reviewed: 2026-12-06. Source archive: `docs/SASViyaV4_0BZQNW_lts_2026.09_20261204.1796421930386_multipleAssets_1796567381009.zip`. ESI guidance reviewed from user-supplied [`docs/espex.pdf`](espex.pdf), document set v_076.

## Safe handling

The outer ZIP contains three items: a certificate ZIP, a license JWT, and a deployment-assets TGZ. The JWT and certificate archive were identified by filename only; neither was opened or printed. The outer order archive is ignored by `.gitignore` because it bundles credentials. Keep this archive out of source control and logs.

## Identity and scope

The deployment assets' `sas-bases/docs/index.htm` identifies order `0BZQNW`, Version `Long-Term Support 2026.09`, and R/P release `20261204.1796421930386`. The TGZ contains SAS Viya Platform `sas-bases` deployment resources. It is not the ESI container image and does not include an ESI host-installation guide. The ESI image/build and its matching installation material are still needed to verify ESI-specific host prerequisites and standalone deployment procedure.

The user confirms that this is the intended order to install as ESP Standalone with ESI, and specified the [SAS ESP Kubernetes/ESI documentation v_076](https://documentation.sas.com/doc/en/espcdc/v_076/espex/n1h32i4ez0kadvn1rwbuiaclx2q4.htm#p0ne7aaxz22vcin1q5wbry9v5kky) as the procedure source. The matching user-supplied PDF is now locally readable. Its own-cluster procedure describes the needed ESI configuration and requires an existing Kubernetes cluster. The ESI runtime image remains a separate artifact and must be obtained using SAS Mirror Manager according to the guide.

## ESI requirements from the v_076 guide

- PostgreSQL storage must use an existing **RWO** StorageClass.
- ESP project storage must use an existing **RWX** StorageClass.
- The own-cluster procedure does not provide PVC sizes for those ESI claims. Do not copy the 5Gi default from the general “Managing Persistent Volumes” section or from another deployment topology as an ESI standalone size.
- The user must deploy `ingress-nginx` (default) or `contour` before ESI. The user selected Contour and must supply a TLS secret. K3s's bundled Traefik is not either documented ESI option and should be disabled in the cluster plan.
- ESI working files include sensitive credentials and keys; the guide uses `umask 0077`. The ESI config and kubeconfig must stay outside source control.
- ESI is run in Docker; the host tool checklist includes Docker, Kubernetes CLI tools, `yq`, and SAS Mirror Manager. This supports the requested split: standalone Docker for ESI and K3s's bundled containerd for cluster workloads.
- The guide's work-environment assumptions state RHEL 8. Oracle Linux 9.5 WSL2 remains the user's accepted project premise; this document does not claim the guide explicitly validates OL 9.5 WSL2.

## Storage findings from this order

- The base resource `sas-bases/base/components/sas-event-stream-processing-studio-app/resources.yaml` declares PVC `sas-event-stream-processing-studio-app`, access mode `ReadWriteMany`, request `5Gi`, and no explicit `storageClassName` (so the cluster default applies unless deployment configuration supplies a class).
- The same order's `sas-bases/docs/change_the_storage_size_for_the_sas_event_stream_processing_persistentvolumeclaim.htm` confirms 5 GB as the default capacity and documents a transformer to change size.
- An optional SAS Viya Files persistent-volume overlay declares PVC `sas-files-data`, `ReadWriteMany`, `128Gi`. The accompanying documentation says this backend requires an RWX storage class. This is conditional on enabling that optional backend; it is not evidence that the standalone ESP target needs that additional claim.
- The ESP Studio RWX claim is present in the supplied base resources and is therefore a concrete storage gate for the deployment represented by these assets. Do not assume local-path/RWO can satisfy it.

## Next technical decisions

Bare directories alone are not Kubernetes RWO/RWX storage classes. Kubernetes reports hostPath supports RWO only; RWX needs a backend capable of concurrent mounts, such as NFS, plus a matching provisioner/StorageClass for the ESI-generated claims. Candidate paths are an NFS server external to this WSL distro or an NFS server inside the distro. The prior discovery only showed NFS utilities/module metadata; it did not test a server, exports, client mounts, or a Kubernetes provisioner. No NFS service was started and no storage was changed while reviewing this archive. The selected ingress is Contour; plan to disable K3s's bundled Traefik, use ServiceLB for Envoy if WSL networking permits, and provide the TLS secret required by the ESI guide.

The user has confirmed the standalone ESP via ESI topology and selected Contour. The next review should resolve the ESI RWX backend, inspect the target availability of required tools (including `mirrormgr`), and prepare an approval-gated NFS/Contour validation plan. Obtain/select the separate ESI runtime image only after approval.

## Evidence classification

- **Confirmed from supplied order assets:** order/release metadata above; ESP Studio base PVC is RWX 5Gi; optional SAS Viya Files backend PVC is RWX 128Gi.
- **Confirmed from outer archive names only:** license JWT and certificate ZIP are present. Their contents were not inspected.
- **Not established:** whether the supplied order's broader deployment assets correspond to ESI standalone's generated PVCs; ESI claim capacities; NFS server functionality in WSL; storage provisioner compatibility; target availability/version of required host tools.
