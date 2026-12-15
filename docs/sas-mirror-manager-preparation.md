# SAS Mirror Manager preparation — ESP LTS 2026.09

Status: SAS Mirror Manager `v0.41.0` is unpacked at `config/mirrormgr/`. The user-provided output from the SAS-internal PC identified the x64 ESI installer tag `cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-standalone-installer:1.28.1-20261209.1796829795668`. That installer image was pulled/exported on the SAS-internal PC, transferred to `config/mirrormgr/sas-esp-esi-1.28.1-linux-amd64.tar`, and loaded into the local Docker image store on 2026-12-15. ESI `configuration initialize` has since succeeded and generated a nine-image workload manifest. The workload images have not yet been pulled, transferred, or imported into K3s containerd. Target order: `0BZQNW`, ESP Standalone, LTS `2026.09`, release `20261204.1796421930386`. Procedure: supplied ESI guide v_076 (`docs/espex.pdf`).

## Minimum required inputs

- The order certificates ZIP for order `0BZQNW`. It has been copied from the outer archive to `config/mirrormgr/private/`; its internal files and certificate values have not been printed or inspected. Mirror Manager has read the ZIP as an input.
- SAS Mirror Manager for Linux x86_64 is unpacked locally in `config/mirrormgr/`; version `v0.41.0`.
- The user-selected Git-ignored project directory `config/mirrormgr/private/` with mode `0700`; sensitive files there use mode `0600`. The entire `config/mirrormgr/` tree is ignored by Git.
- Access to SAS endpoints only when the user explicitly approves network access. The supplied ESI guide lists `api.sas.com`, `dl.k8s.io`, `releases.hashicorp.com`, and `registry.terraform.io` for ESI runtime dependencies; Mirror Manager registry access is order-specific and is not yet tested.

## Current tool check

On the current workspace shell, `docker`, `kubectl`, `unzip`, and `sha256sum` are on `PATH`; `yq` is not. The local binary at `config/mirrormgr/mirrormgr --version` reports `v0.41.0`, build `2026-11-11`, `linux/amd64`. Its SHA-256 is `869ac82c06a09984b594fe5cee247d19ef34c1bd434432c66bf0df2c8a1449d8`; the archive SHA-256 is `f7fe1d6ff64aebf90c998e109cc2221d920eb69a7d5b83fb29c31a2e37df9683`. No SAS-published checksum was checked, so these hashes are local identification records, not independent authenticity verification. This is a workspace-shell check, not a fresh check inside Oracle Linux. The v_076 guide requires Docker, `kubectl`, `yq`, and SAS Mirror Manager.

## Safe preparation sequence

1. The Linux x86_64 SAS Mirror Manager package is already unpacked in `config/mirrormgr/`. The order certificates ZIP is copied from the outer archive to Git-ignored `config/mirrormgr/private/`, per user direction; its directory mode is `0700` and file mode `0600`. Do not add it to Git.
2. Package filename and local SHA-256 are recorded above. The version output confirms the binary architecture. Do not treat a locally calculated digest as proof of authenticity without a SAS-published checksum.
3. The tag lookup succeeded on the user's SAS-internal PC. Its output included both `aarch64` and `x64` repositories; this x86_64 WSL target needs the x64 ESI tag recorded above. The tag query itself does not download images.
4. **Completed:** on the SAS-internal PC, the user authenticated through the SAS registry workflow, pulled the selected ESI image, and exported it as a Docker archive. The archive was transferred into `config/mirrormgr/` and its SHA-256 compared with the source copy. After explicit approval, it was loaded into the target Docker Engine. See the ESI image digest/checksum and exact commands in [`docs/esi-preparation.md`](esi-preparation.md).

   ```bash
   docker pull --platform=linux/amd64 'cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-standalone-installer:1.28.1-20261209.1796829795668'
   docker image save --output sas-esp-esi-1.28.1-linux-amd64.tar 'cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-standalone-installer:1.28.1-20261209.1796829795668'
   sha256sum sas-esp-esi-1.28.1-linux-amd64.tar
   ```

   Historical commands on the SAS-internal PC were:

   ```bash
   docker pull --platform=linux/amd64 'cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-standalone-installer:1.28.1-20261209.1796829795668'
   docker image save --output sas-esp-esi-1.28.1-linux-amd64.tar 'cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-standalone-installer:1.28.1-20261209.1796829795668'
   sha256sum sas-esp-esi-1.28.1-linux-amd64.tar
   ```

   The ESI archive SHA-256 and Docker image digest are recorded in [`docs/esi-preparation.md`](esi-preparation.md). Docker documents `image save` as a tar archive restorable with `image load`. [Docker image save](https://docs.docker.com/reference/cli/docker/image/save/), [Docker image load](https://docs.docker.com/reference/cli/docker/image/load/)
5. **Next: workload images.** Use the ESI-generated `config/esp/private/deploy/sas-esp-esi-images.yaml` to pull the nine exact images on the SAS-connected PC, including public third-party images. Transfer archives and checksums to the project. Import them into K3s containerd under the `k8s.io` namespace, not just Docker. The manifest currently has no mirror URIs. Check image pull policies and expected tags before deployment; see the image list in [`docs/esi-preparation.md`](esi-preparation.md).

## Actions intentionally deferred

- Installing `mirrormgr` or `yq` into system paths.
- Reading or printing certificate contents or the license JWT.
- Importing the nine workload images into K3s containerd, installing `yq`, and running `workflow run` remain deferred. The ESI installer image pull/export/import and ESI configuration initialization are complete.

The order cert ZIP remains in Git-ignored `config/mirrormgr/private/` with restricted permissions. The successful tag lookup and ESI image pull/export were performed on the SAS-internal PC. The ESI installer archive is loaded into Docker; the next image task is preparing the nine workload images for K3s containerd. Do not add a hosts-file entry or hard-code an IP for `sestest.unx.sas.com`.

## Execution record — approved tag lookup

Commands run:

```bash
mkdir -p config/mirrormgr/private
chmod 0700 config/mirrormgr/private
unzip -p docs/SASViyaV4_0BZQNW_lts_2026.09_20261204.1796421930386_multipleAssets_1796567381009.zip SASViyaV4_0BZQNW_certs.zip > config/mirrormgr/private/SASViyaV4_0BZQNW_certs.zip
chmod 0600 config/mirrormgr/private/SASViyaV4_0BZQNW_certs.zip
config/mirrormgr/mirrormgr list remote docker tags --latest --deployment-data config/mirrormgr/private/SASViyaV4_0BZQNW_certs.zip | grep -F sas-event-stream-processing-standalone-installer | sort | tail -n 1
```

The private directory and archive modes were verified as `0700` and `0600`; Git confirms the path is ignored. The three attempted tag lookups were:

```bash
config/mirrormgr/mirrormgr list remote docker tags --latest --deployment-data config/mirrormgr/private/SASViyaV4_0BZQNW_certs.zip | grep -F sas-event-stream-processing-standalone-installer | sort | tail -n 1
config/mirrormgr/mirrormgr list remote docker tags --latest --deployment-data config/mirrormgr/private/SASViyaV4_0BZQNW_certs.zip --url https://ses.sas.download/ses | grep -F sas-event-stream-processing-standalone-installer | sort | tail -n 1
config/mirrormgr/mirrormgr list remote docker tags --latest --deployment-data config/mirrormgr/private/SASViyaV4_0BZQNW_certs.zip --config config/mirrormgr/private/mirrormgr.yaml | grep -F sas-event-stream-processing-standalone-installer | sort | tail -n 1
```

All three local WSL attempts failed with `lookup sestest.unx.sas.com on 10.255.255.254:53: no such host`. The explicit URL and isolated config did not alter the entitlement URL. This remains a WSL DNS limitation; see below. The user then supplied `config/mirrormgr/mirrormgr.txt` with successful output from the SAS-internal PC. The command was:

```bash
./mirrormgr list remote docker tags --latest --deployment-data ../SASViyaV4_0BZQNW_certs.zip
```

The output listed x64 and aarch64 tags. The x64 ESI installer tag is:

```text
cr.sas.com/viya-4-x64_oci_linux_2-docker-prod/sas-event-stream-processing-standalone-installer:1.28.1-20261209.1796829795668
```

The command only listed tags; no image was pulled. The raw output file is Git-ignored with `config/mirrormgr/`; do not commit it because it includes the remote shell prompt and may contain sensitive lines. No registry login or image pull has been performed here.

**Next step:** on the SAS-internal PC, use the generated ESI image manifest to pull and export all nine workload images. Transfer the archives and SHA-256 values into the Git-ignored project folder, then import the images into K3s containerd after separate approval. Do not copy credentials into the repository.

## Oracle Linux WSL DNS check — 2026-12-14

The requested checks were run in the actual target distro: `/etc/os-release` reports Oracle Linux Server 9.5, and `uname -a` reports `6.18.58.1-microsoft-standard-WSL2`. `/etc/resolv.conf` is WSL-generated and currently contains `nameserver 10.255.255.254` and search domain `docsis.vodafone.cz`. Read-only `getent ahostsv4` checks returned exit code `2` (no address) for both `sestest.unx.sas.com` and the SAS-documented default `ses.sas.download`. Therefore this WSL DNS configuration currently cannot resolve either candidate host. No DNS, network, Windows, or WSL configuration was changed.

Metadata-only archive check: the outer order archive is timestamped 2026-12-06 16:46 local; its `SASViyaV4_0BZQNW_certs.zip` member timestamp is 2026-12-06 14:20:40 UTC. The extracted file was copied on 2026-12-14. These timestamps establish the archive's embedded member date, but do not establish when it was downloaded from My SAS or whether it is still the current certificates asset.

Follow-up after the user requested another verification: `getent ahostsv4 sestest.unx.sas.com` and `getent ahostsv4 ses.sas.download` again both returned exit code `2`; no tag lookup was retried. File timestamps were unchanged. No DNS or network configuration was modified.

This verifies that the WSL target cannot resolve the SAS hosts. The user has bypassed that issue for tag discovery by running Mirror Manager on an SAS-internal PC. Do not add a hosts entry or hard-code an IP. If later ESI preparation requires outbound SAS APIs from WSL, it will need a separate approved network path or pre-populated ESI working directory as described by v_076.

## References

- User-supplied [SAS ESP ESI guide v_076](espex.pdf), especially “Work Environment Requirements,” “Network Access Requirements,” and “Determine Image Details and Registry Credentials.”
- [SAS Viya Install Center](https://support.sas.com/en/documentation/install-center/viya.html) links to the current deployment tools and My SAS order workflow.
- [SAS Viya Deployment Guide: Mirror Manager acquisition](https://documentation.sas.com/api/collections/sasadmincdc/v_016/docsets/dplyml0phy0dkr/content/dplyml0phy0dkr.pdf?locale=en) describes using the current architecture package from My SAS; do not apply its generic mirror-creation commands to this ESP ESI workflow.
