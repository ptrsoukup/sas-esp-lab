#!/usr/bin/env bash
echo "========== OS AND KERNEL =========="
cat /etc/os-release
uname -a
uname -m

echo "========== INIT PROCESS =========="
ps -p 1 -o pid,ppid,comm,args

echo "========== SYSTEMD =========="
systemctl --version
systemctl is-system-running
systemctl is-active systemd-journald
systemctl status --no-pager systemd-journald

echo "========== CGROUP FILESYSTEM =========="
stat -f -c '%T' /sys/fs/cgroup
findmnt /sys/fs/cgroup

echo "========== CGROUP CONTROLLERS =========="
cat /sys/fs/cgroup/cgroup.controllers
cat /sys/fs/cgroup/cgroup.subtree_control

echo "========== CGROUP LIMITS =========="
for f in memory.max memory.current memory.high cpu.max cpu.weight pids.max; do
    echo "--- $f ---"
    cat "/sys/fs/cgroup/$f" 2>&1
done

echo "========== CGROUP PROCESS =========="
cat /proc/self/cgroup

echo "========== LOADED MODULES =========="
lsmod

echo "========== FILESYSTEMS =========="
cat /proc/filesystems

echo "========== MODULE METADATA =========="
for m in overlay bridge br_netfilter nf_conntrack ip_tables iptable_nat veth tun vxlan nfs nfsd; do
    echo "--- $m ---"
    modinfo "$m" 2>&1 | head -15
done

echo "========== KERNEL CONFIG =========="
if [ -r /proc/config.gz ]; then
    zcat /proc/config.gz | grep -E 'CONFIG_(CGROUPS|OVERLAY_FS|BRIDGE|BRIDGE_NETFILTER|NF_CONNTRACK|IP_NF_IPTABLES|IP_NF_NAT|VETH|TUN|VXLAN|NFS_FS|NFSD)='
elif [ -r "/boot/config-$(uname -r)" ]; then
    grep -E 'CONFIG_(CGROUPS|OVERLAY_FS|BRIDGE|BRIDGE_NETFILTER|NF_CONNTRACK|IP_NF_IPTABLES|IP_NF_NAT|VETH|TUN|VXLAN|NFS_FS|NFSD)=' "/boot/config-$(uname -r)"
else
    echo "Kernel config file not available"
fi

echo "========== NETWORK INTERFACES =========="
ip -br addr

echo "========== ROUTING =========="
ip route
ip rule

echo "========== DNS =========="
cat /etc/resolv.conf
getent hosts localhost

echo "========== IP TABLES =========="
iptables -V
iptables -t nat -S
ip6tables -S

echo "========== SYSCTL =========="
for p in \
    net.ipv4.ip_forward \
    net.bridge.bridge-nf-call-iptables \
    net.bridge.bridge-nf-call-ip6tables \
    net.ipv4.conf.all.rp_filter
do
    sysctl "$p" 2>&1
done

echo "========== NFS PACKAGES =========="
rpm -q nfs-utils rpcbind

echo "========== NFS BINARIES =========="
command -v mount.nfs
command -v rpc.nfsd
command -v exportfs
command -v rpcbind

echo "========== NFS MODULES =========="
modinfo nfs
modinfo nfsd

echo "========== NFS SERVICES =========="
systemctl status --no-pager nfs-server
systemctl status --no-pager rpcbind

echo "========== NFS MOUNTS =========="
findmnt -t nfs,nfs4

echo "========== CPU =========="
lscpu

echo "========== MEMORY =========="
free -h
cat /proc/meminfo | head -25

echo "========== STORAGE =========="
df -hT
lsblk -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINTS

echo "========== MOUNT OPTIONS =========="
findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS

echo "========== CONTAINER AND K8S TOOLS =========="
for c in docker dockerd containerd ctr runc kubectl helm k3s; do
    printf "%-15s " "$c"
    command -v "$c" || echo "not installed / not in PATH"
done

echo "========== REQUIRED UTILITIES =========="
for c in curl jq yq unzip tar sha256sum base64 grep cut; do
    printf "%-15s " "$c"
    command -v "$c" || echo "not installed / not in PATH"
done

echo "========== SELINUX =========="
getenforce 2>&1

echo "========== INSTALLED RELEVANT PACKAGES =========="
rpm -qa | grep -Ei 'systemd|container|docker|k3s|nfs|iptables|nftables|policycoreutils' | sort
