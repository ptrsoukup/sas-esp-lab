# cgroup v2 CPU controller analysis

Updated: 2026-12-05 from the user-provided `scripts/stage2-preflight.txt` and official systemd, Oracle Linux 9, Kubernetes, and K3s documentation.

## Finding

The report shows:

- At `/sys/fs/cgroup`, `cgroup.controllers` includes `cpu`, so the running kernel exposes the controller.
- At the same root, `cgroup.subtree_control` lists only `memory pids`; controllers in this list are enabled for child cgroups.
- Accordingly, `system.slice/cgroup.controllers` and `system.slice/cgroup.subtree_control` list only `memory pids`, and the `cpu.max` interface is absent below that point.
- `CPUAccounting=yes` is reported for the system manager, `system.slice`, and `user.slice`.

## Cause

This is not evidence that the kernel lacks CPU cgroup support or that WSL failed to initialize systemd. The apparent contradiction comes from treating `CPUAccounting=yes` as a request to enable the `cpu` controller. Under the unified cgroup v2 hierarchy, systemd documents CPU accounting as always available; the setting has no effect. CPU control is activated when a unit has an actual CPU resource-control property such as `CPUWeight=` or `CPUQuota=`. The current snapshot has no such setting activating the controller in the service hierarchy, so systemd/kernel have not propagated it there. This is expected lazy controller activation.

The reason is supported by [systemd 252 resource-control documentation](https://www.freedesktop.org/software/systemd/man/252/systemd.resource-control.html), the version reported by the target, and by the kernel's [cgroup v2 controller rules](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-6.18.y/Documentation/admin-guide/cgroup-v2.rst).

## Impact

K3s's published installation requirements say K3s needs cgroups to start as a systemd service. This target has a mounted cgroup v2 hierarchy and enabled memory/pids controllers. K3s documentation does not state that the CPU controller must already be enabled for K3s installation or startup. Therefore the absent CPU controller **is not, by itself, a K3s install blocker**.

Kubernetes and its runtime use cgroups to enforce pod and container CPU/memory resources. Until CPU control is activated and verified in the K3s delegated subtree, workloads' CPU requests/limits cannot be assumed to be enforced correctly. That is a workload-validation gate, not evidence that K3s cannot start. See [K3s requirements](https://docs.k3s.io/installation/requirements) and [Kubernetes cgroup v2 requirements](https://kubernetes.io/docs/concepts/architecture/cgroups/).

## Supported remedy for CPU workload controls

Oracle Linux 9 documents managing cgroup v2 through systemd resource properties and `systemctl set-property`; `CPUWeight=` controls the cgroup v2 CPU controller. K3s's service template uses `Delegate=yes`, allowing the service to manage its child cgroups. For the selected K3s release, inspect the generated unit to confirm delegation, then apply `CPUWeight=` to the K3s service and verify CPU controller propagation and an actual pod CPU limit. References: [Oracle Linux 9: Using systemd to Manage cgroups v2](https://docs.oracle.com/en/operating-systems/oracle-linux/9/systemd/SystemdMngCgroupsV2.html), [K3s service template](https://github.com/k3s-io/k3s/blob/main/k3s.service).

Candidate command **for a later, separately approved stage after K3s is installed**:

```bash
sudo systemctl set-property --runtime k3s.service CPUWeight=100
```

Purpose: ask systemd to enable CPU control for the K3s service and make it available to its delegated cgroup subtree. Expected effect: the CPU controller becomes active along the required hierarchy, and K3s receives a default weight of 100 among its siblings. This can change CPU scheduling fairness between systemd units under contention; `100` is the normal default weight. The `--runtime` setting is temporary and is lost when the service manager/WSL instance restarts, so a durable configuration would require a separately reviewed unit drop-in.

Read-only verification after an approved application should inspect `systemctl show k3s.service -p Delegate -p CPUWeight -p ControlGroup` and the `cgroup.controllers` / `cgroup.subtree_control` files from the K3s service cgroup down its delegated hierarchy, then exercise a pod with CPU requests and limits. Do not write to cgroup files directly.

Rollback candidate, also requiring approval and only after checking K3s's active delegated subtree:

```bash
sudo systemctl set-property --runtime k3s.service CPUWeight=
```

This removes the runtime CPU weight override; it may not remove the controller while delegated descendants still need it. Revalidate the hierarchy after rollback. No command in this document has been run.

## Classification

- **Confirmed fact:** kernel root exposes `cpu`; it is not enabled for `system.slice` children in the snapshot.
- **Confirmed fact:** systemd 252 reports `CPUAccounting=yes`; that property is a no-op for controller activation on cgroup v2.
- **Confirmed interpretation:** current state is consistent with on-demand controller activation, not a demonstrated defect.
- **Supported method:** systemd `CPUWeight=` resource control is documented by Oracle Linux 9 and systemd.
- **Unverified on this target:** exact selected K3s unit's delegation behavior and CPU limit enforcement; validate after approved K3s installation.
- **Risk:** until activated and validated, do not rely on Kubernetes pod CPU requests/limits for resource control.
