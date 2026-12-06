#!/usr/bin/env bash
set -Eeuo pipefail

# Read-only Stage 2 preflight for Oracle Linux 9.5 under WSL2.
# This script deliberately has no installation or configuration mode.

readonly SCRIPT_NAME="${0##*/}"
readonly CGROUP_ROOT="/sys/fs/cgroup"

usage() {
    cat <<EOF
Usage: ${SCRIPT_NAME} [--dry-run]

Read-only checks for the Stage 2 preparation gate. The default mode is the
same as --dry-run. No packages, services, kernel settings, or files are changed.
Run from a normal, non-root shell inside the target OracleLinux_9_5 distro.
EOF
}

case "${1:-}" in
    ""|--dry-run) ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

section() { printf '\n========== %s ==========\n' "$1"; }
note() { printf 'INFO: %s\n' "$*"; }
warn() { printf 'WARN: %s\n' "$*"; }

section "MODE AND USER"
note "Read-only mode; no system changes are available in this script."
id
if (( EUID == 0 )); then
    warn "Running as UID 0. For a representative user-session cgroup check, rerun as the configured regular user."
fi

section "OS AND VIRTUALIZATION"
cat /etc/os-release
uname -a
uname -m
if command -v systemd-detect-virt >/dev/null 2>&1; then
    systemd-detect-virt || true
else
    warn "systemd-detect-virt is not installed."
fi

section "SYSTEMD"
ps -p 1 -o pid,ppid,comm,args
if [[ -r /etc/wsl.conf ]]; then
    cat /etc/wsl.conf
else
    warn "/etc/wsl.conf is not readable."
fi
if command -v systemctl >/dev/null 2>&1; then
    systemctl --version
    systemctl show --property=DefaultCPUAccounting --property=DefaultMemoryAccounting --property=DefaultTasksAccounting 2>&1 || true
    for unit in system.slice user.slice; do
        printf '\n-- systemd unit properties: %s --\n' "$unit"
        systemctl show "$unit" --property=CPUAccounting --property=MemoryAccounting --property=TasksAccounting --property=ControlGroup 2>&1 || true
    done
    if systemd_state=$(systemctl is-system-running 2>&1); then
        printf 'systemctl is-system-running: %s\n' "$systemd_state"
    else
        rc=$?
        warn "systemctl is-system-running returned ${rc}: ${systemd_state}"
    fi
else
    warn "systemctl is not installed."
fi

section "CGROUP V2 AND CURRENT PROCESS HIERARCHY"
if [[ -e "$CGROUP_ROOT" ]]; then
    stat -f -c 'filesystem=%T' "$CGROUP_ROOT" 2>&1 || true
    findmnt -no TARGET,FSTYPE,OPTIONS "$CGROUP_ROOT" 2>&1 || true
    if [[ -r "$CGROUP_ROOT/cgroup.controllers" ]]; then
        printf 'root controllers: '
        cat "$CGROUP_ROOT/cgroup.controllers"
        printf 'root subtree_control: '
        cat "$CGROUP_ROOT/cgroup.subtree_control"
    fi

    cgroup_rel=$(awk -F: '$1 == "0" {print $3; exit}' /proc/self/cgroup)
    if [[ -n "$cgroup_rel" ]]; then
        printf 'current process cgroup: %s\n' "$cgroup_rel"
        cgroup_dir="${CGROUP_ROOT}${cgroup_rel}"
        while [[ "$cgroup_dir" == "$CGROUP_ROOT"* ]]; do
            printf '\n-- %s --\n' "$cgroup_dir"
            for f in cgroup.controllers cgroup.subtree_control memory.max cpu.max pids.max; do
                if [[ -r "$cgroup_dir/$f" ]]; then
                    printf '%s: ' "$f"
                    tr '\n' ' ' < "$cgroup_dir/$f"
                    printf '\n'
                fi
            done
            [[ "$cgroup_dir" == "$CGROUP_ROOT" ]] && break
            cgroup_dir="${cgroup_dir%/*}"
        done
    else
        warn "Could not determine the current unified cgroup path."
    fi

    for slice_dir in "$CGROUP_ROOT/system.slice" "$CGROUP_ROOT/user.slice"; do
        if [[ -d "$slice_dir" ]]; then
            printf '\n-- service/user slice: %s --\n' "$slice_dir"
            for f in cgroup.controllers cgroup.subtree_control cpu.max memory.max pids.max; do
                if [[ -r "$slice_dir/$f" ]]; then
                    printf '%s: ' "$f"
                    tr '\n' ' ' < "$slice_dir/$f"
                    printf '\n'
                fi
            done
        else
            warn "$slice_dir is not present."
        fi
    done
else
    warn "$CGROUP_ROOT is not present."
fi

section "SWAP AND FORWARDING"
cat /proc/swaps
if command -v sysctl >/dev/null 2>&1; then
    for key in net.ipv4.ip_forward net.bridge.bridge-nf-call-iptables net.bridge.bridge-nf-call-ip6tables; do
        if value=$(sysctl -n "$key" 2>&1); then
            printf '%s=%s\n' "$key" "$value"
        else
            rc=$?
            warn "sysctl read ${key} returned ${rc}: ${value}"
        fi
    done
fi

section "AVAILABLE RESOURCES"
free -h
nproc
df -hT / "$HOME" 2>&1 || true
if [[ -d /mnt/c ]]; then
    df -hT /mnt/c 2>&1 || true
fi

section "COMMAND INVENTORY"
note "This inventory is not a substitute for the ESI 2026.09 LTS installation guide."
for command_name in base64 curl cut docker grep jq kubectl mirrormgr sha256sum unzip yq; do
    printf '%-12s' "$command_name"
    if command_path=$(command -v "$command_name" 2>/dev/null); then
        printf '%s\n' "$command_path"
    else
        printf '%s\n' "not found"
    fi
done

section "GATE"
note "No packages were installed, no services were started, and no sysctl/cgroup values were changed."
note "Package installation remains blocked until its package names and sources are confirmed against the exact SAS ESP ESI 2026.09 LTS guide."
