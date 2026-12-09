#!/bin/bash
# Health Report (RHEL/AWS), Author: michael.quintero@gmail.com, v2

[ "$(id -u)" -eq 0 ] || { echo "run as root"; exit 1; }

REPORT="/root/health_report_$(hostname -s)_$(date +%F_%H%M).txt"
exec 3>&1
exec > "$REPORT" 2>&1

section() {
    echo
    echo "============================================================"
    echo "== $1"
    echo "============================================================"
    echo
}

echo "AWS LINUX SYSTEM HEALTH REPORT v2"
echo "Generated on: $(date -u +%FT%TZ)"

# ------------------------------------------------------------
section "SYSTEM IDENTITY"
hostnamectl
echo
echo "SELinux Mode: $(getenforce)"

# ------------------------------------------------------------
section "OS RELEASE AND KERNEL"
cat /etc/redhat-release 2>/dev/null || cat /etc/os-release
echo
uname -r
echo
echo "Installed kernels:"
rpm -q kernel

# ------------------------------------------------------------
section "UPTIME AND LOAD"
uptime
echo
vmstat 1 5

# ------------------------------------------------------------
section "MEMORY AND SWAP"
free -m
echo
swapon --show

# ------------------------------------------------------------
section "FILESYSTEMS AND STORAGE"
df -hT
echo
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,SERIAL

# ------------------------------------------------------------
section "LVM STRUCTURE"
pvs 2>/dev/null
vgs 2>/dev/null
lvs 2>/dev/null

# ------------------------------------------------------------
section "AWS PLATFORM"
echo "SSM Agent:"
systemctl status amazon-ssm-agent --no-pager 2>/dev/null | grep -E "Loaded:|Active:"
rpm -q amazon-ssm-agent
echo
echo "Instance metadata (IMDSv2):"
TOKEN=$(curl -s --noproxy '*' --connect-timeout 3 --max-time 5 -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
if [ -n "$TOKEN" ]; then
    for p in instance-id instance-type ami-id placement/availability-zone placement/region; do
        printf '%s: %s\n' "$p" "$(curl -s --noproxy '*' --connect-timeout 3 --max-time 5 -H "X-aws-ec2-metadata-token: $TOKEN" "http://169.254.169.254/latest/meta-data/$p")"
    done
else
    echo "IMDS unreachable"
fi
echo
echo "ENA / NVMe drivers loaded:"
lsmod | grep -E '^(ena|nvme)'

# ------------------------------------------------------------
section "NETWORK CONFIGURATION"
ip addr
echo
echo "Routing Table:"
ip route
echo
echo "DNS Resolver:"
cat /etc/resolv.conf
echo
echo "Legacy ifcfg files:"
ls /etc/sysconfig/network-scripts/ifcfg-* 2>/dev/null
echo
echo "NetworkManager keyfiles:"
ls /etc/NetworkManager/system-connections/ 2>/dev/null

# ------------------------------------------------------------
section "SERVICES"
echo "Enabled Services:"
systemctl list-unit-files --state=enabled --no-pager
echo
echo "Failed Services:"
systemctl --failed --no-pager

# ------------------------------------------------------------
section "PACKAGE SOURCES"
dnf repolist 2>/dev/null || yum repolist
echo
echo "Non-Red Hat RPMs (by vendor):"
rpm -qa --qf '%{VENDOR}\t%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' | grep -v '^Red Hat' | sort

# ------------------------------------------------------------
section "RPM INTEGRITY (non-config files changed)"
rpm -Va | grep -vE '^.{9} +c /'

# ------------------------------------------------------------
section "LOG ERRORS THIS BOOT (priority err and above)"
journalctl -p 3 -b --no-pager

# ------------------------------------------------------------
section "CONFIG SNAPSHOTS"
echo "/etc/fstab:"
cat /etc/fstab
echo
echo "/etc/hosts:"
cat /etc/hosts
echo
echo "sshd effective config:"
sshd -T 2>/dev/null || grep -vE '^(#|$)' /etc/ssh/sshd_config
echo
echo "/etc/selinux/config:"
grep -vE '^(#|$)' /etc/selinux/config 2>/dev/null
echo
echo "sysctl settings:"
cat /etc/sysctl.conf /etc/sysctl.d/*.conf 2>/dev/null | grep -vE '^(#|$)'

# ------------------------------------------------------------
section "SUMMARY"
df -h / /boot /var /usr /tmp 2>/dev/null
echo
systemctl --failed --no-pager

# ------------------------------------------------------------
echo
echo "SYSTEM HEALTH REPORT COMPLETE: $REPORT"

cat "$REPORT" >&3
echo "Saved to: $REPORT" >&3
