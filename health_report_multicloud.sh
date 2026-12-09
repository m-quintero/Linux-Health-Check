#!/bin/bash
# Health Report (RHEL on AWS & Azure), Author: michael.quintero@gmail.com, v3-alpha
# ALPHA: not fully tested. Use health_report.sh (Azure) or health_report_aws.sh (AWS) for real work.

[ "$(id -u)" -eq 0 ] || { echo "run as root"; exit 1; }

REPORT="/root/health_report_$(hostname -s)_$(date +%F_%H%M).txt"
exec 3>&1
exec > "$REPORT" 2>&1

IMDS="http://169.254.169.254"
CURL="curl -sf --noproxy * --connect-timeout 2 --max-time 5"

section() {
    echo
    echo "============================================================"
    echo "== $1"
    echo "============================================================"
    echo
}

# ------------------------------------------------------------
CLOUD="unknown"
TOKEN=$($CURL -X PUT "$IMDS/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 120")
if [ -n "$TOKEN" ]; then
    CLOUD="aws"
else
    AZENV=$($CURL -H "Metadata:true" "$IMDS/metadata/instance/compute/azEnvironment?api-version=2021-02-01&format=text")
    [ -n "$AZENV" ] && CLOUD="azure"
fi

echo "LINUX SYSTEM HEALTH REPORT v3-alpha (multicloud)"
echo "Generated on: $(date -u +%FT%TZ)"
echo "Cloud detected: $CLOUD${AZENV:+ ($AZENV)}"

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
section "CLOUD PLATFORM ($CLOUD)"
case "$CLOUD" in
aws)
    echo "SSM Agent:"
    systemctl status amazon-ssm-agent --no-pager 2>/dev/null | grep -E "Loaded:|Active:"
    rpm -q amazon-ssm-agent
    echo
    echo "Instance metadata (IMDSv2):"
    for p in instance-id instance-type ami-id placement/availability-zone placement/region; do
        printf '%s: %s\n' "$p" "$($CURL -H "X-aws-ec2-metadata-token: $TOKEN" "$IMDS/latest/meta-data/$p")"
    done
    echo
    echo "ENA / NVMe drivers loaded:"
    lsmod | grep -E '^(ena|nvme)'
    ;;
azure)
    echo "Azure Linux Agent:"
    systemctl status waagent --no-pager 2>/dev/null | grep -E "Loaded:|Active:"
    waagent --version 2>/dev/null | head -2
    echo
    echo "Instance metadata:"
    for p in name vmSize location zone resourceGroupName azEnvironment; do
        printf '%s: %s\n' "$p" "$($CURL -H "Metadata:true" "$IMDS/metadata/instance/compute/$p?api-version=2021-02-01&format=text")"
    done
    echo
    echo "Azure disk map (LUNs, root, resource disk):"
    ls -l /dev/disk/azure/ /dev/disk/azure/scsi1/ 2>/dev/null
    echo
    echo "Hyper-V / accelerated networking drivers loaded:"
    lsmod | grep -E '^(hv_|mlx)'
    ;;
*)
    echo "No cloud metadata service answered. Platform checks skipped."
    ;;
esac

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
