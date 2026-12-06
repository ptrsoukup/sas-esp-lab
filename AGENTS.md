
# SAS ESP Lab - Agent Instructions

## 1. Project objective

Prepare and install SAS Event Stream Processing (ESP)
Standalone using SAS ESP ESI in a dedicated Oracle Linux
9.5 WSL2 distribution.

Target environment:
- Windows 11 Pro
- WSL2
- Oracle Linux 9.5
- K3s
- containerd for Kubernetes workloads
- Docker Engine only where required by SAS tooling
- SAS ESP Standalone using SAS ESP ESI

This is a laboratory environment, not production.

## 2. Mandatory operating rules

- Work only inside this repository.
- Do not modify other WSL distributions.
- Do not modify Windows configuration.
- Never edit the global Windows .wslconfig.
- Do not stop or restart unrelated WSL distributions.
- Do not execute commands as root automatically.
- Never use unrestricted or full-access execution modes.
- Do not install or deploy anything without explicit user approval.
- Do not invent SAS ESI configuration parameters.
- Use documentation matching the exact SAS ESI release.
- Report uncertainty and unsupported platform assumptions.

## 3. Approval requirements

Always request explicit approval before:

- Running sudo commands.
- Installing or removing operating system packages.
- Changing system services or system configuration.
- Installing Docker or K3s.
- Changing firewall, networking, DNS or routing.
- Creating Kubernetes namespaces or persistent volumes.
- Installing storage provisioners.
- Downloading or importing SAS container images.
- Running SAS ESP ESI deployment workflows.
- Deleting Kubernetes resources.
- Removing Docker images, volumes or containers.
- Modifying files outside this repository.

Before requesting approval, explain:
1. Exact command(s).
2. Purpose.
3. Expected changes.
4. Risks.
5. Rollback procedure.

## 4. Prohibited operations without explicit approval

Never execute these automatically:

- rm -rf
- kubectl delete
- helm uninstall
- docker system prune
- docker volume prune
- wsl --shutdown
- wsl --unregister
- Changes to /etc or /usr
- Changes to /var/lib/rancher
- Changes to global WSL configuration
- Deletion of PVCs or Kubernetes namespaces

Do not use destructive commands as a troubleshooting shortcut.

## 5. Credentials and secrets

- Never request passwords in chat.
- Never print secrets into logs.
- Never commit credentials.
- Never expose license JWT files.
- Never expose SAS API Client Secrets.
- Use placeholders in generated configuration.
- Do not read or inspect private credential files unless
  explicitly required and approved.

## 6. Implementation rules

- Prefer idempotent Bash scripts.
- Use set -Eeuo pipefail where appropriate.
- Validate prerequisites before changing the system.
- Include clear logging and error handling.
- Separate discovery, installation and deployment.
- Provide dry-run support where practical.
- Never silently ignore failed commands.
- Do not continue after a failed validation.
- Document every configuration change.

## 7. SAS-specific rules

- Verify the exact SAS ESP ESI release.
- Use the matching official SAS documentation.
- Verify all required storage classes.
- Validate RWO and RWX requirements separately.
- Do not assume NFS server support in WSL.
- Do not assume Oracle Linux 9.5 WSL2 is a
  SAS-supported platform.
- Do not guess missing SAS configuration fields.

## 8. Required workflow

Work in these stages:

1. Discovery only.
2. Compatibility and architecture assessment.
3. Installation plan.
4. Oracle Linux preparation.
5. Docker installation, if required.
6. K3s installation.
7. Storage configuration and validation.
8. SAS Mirror Manager preparation.
9. SAS ESP ESI configuration.
10. SAS ESP deployment.
11. Post-installation validation.

Do not proceed to the next stage until the user
has reviewed and approved the current stage.

## 9. Reporting

At the end of each stage report:

- Actions performed.
- Files created or modified.
- Commands executed.
- Validation results.
- Known issues.
- Next recommended action.
- Any approval required.

## 10. Git commits

- When the user explicitly asks to commit, create a Git commit for the reviewed repository changes from the requested task.
- Before committing, inspect repository status and the complete staged diff. Exclude credentials, secrets, ignored order archives, and unrelated files.
- Do not amend existing commits, rewrite history, or push to a remote unless the user explicitly asks.
- If the repository has no prior commit and contains only untracked project files, review the initial project baseline and exclude sensitive or unrelated artifacts before creating the first commit.
