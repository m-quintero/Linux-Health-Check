# Linux-Health-Check

LINUX-HEALTH-CHECK is a quick & dirty way to grab a full snapshot of a Linux VM. There are three scripts:

| Script | Platform | Status |
|---|---|---|
| `health_report.sh` | RHEL on Azure | Stable |
| `health_report_aws.sh` | RHEL on AWS EC2, including GovCloud | Stable |
| `health_report_multicloud.sh` | RHEL on AWS or Azure, detects which | **Alpha** |

Each one pulls together system details, storage layout, networking, service status, cloud platform info, and RPM drift into one easy to read report. None of them touch or modify the system at all. They just tell you what shape the VM is in.

The goal is to save time and give teams a clean baseline before upgrades, patching, or troubleshooting sessions.

# What the Scripts Do
Each script collects a bunch of useful details and puts them into a single report. Here is what all of them check:
- System identity and SELinux mode
- OS release and kernel
- Uptime, load, and basic performance data
- Memory and swap usage
- Filesystems, storage, and LVM layout
- Network configuration, DNS, and old ifcfg scripts
- Enabled and failed services
- Repositories and third-party RPMs
- RPM integrity (missing or modified files)
- Key config files
- Basic log errors

**Azure (`health_report.sh`) adds:**
- Azure disk layout and SMART health (when available)
- Azure Linux Agent status and basic Azure metadata

**AWS (`health_report_aws.sh`) adds:**
- SSM Agent status
- Instance details through IMDSv2 (instance ID, type, AMI, AZ, region)
- Disk serials, so NVMe devices can be matched to their EBS volumes
- Loaded ENA and NVMe drivers
- Installed kernels and `/boot` free space
- NetworkManager keyfiles, effective sshd config, and sysctl.d settings

This makes it easier for teams to compare systems, catch problems early, and avoid upgrade failures caused by things like low disk space or broken services.

# Multicloud Script (Alpha)

`health_report_multicloud.sh` is one script for both clouds. It works out where it's running and runs the matching platform checks; everything else is shared.

**How it detects the cloud:**
- Asks for an IMDSv2 token first. Only EC2 hands one back
- Otherwise asks Azure's metadata service for its environment, which also shows Public vs US Government
- If neither answers, it reports `unknown` and skips the platform section

**Platform checks:**
- **AWS:** SSM Agent, instance details through IMDSv2, ENA and NVMe drivers
- **Azure:** Azure Linux Agent, selected instance details, the `/dev/disk/azure` LUN map, Hyper-V and accelerated networking drivers

The shared checks match `health_report_aws.sh`, including installed kernels, `/boot`, NetworkManager keyfiles, effective sshd config, and sysctl.d settings.

**It hasn't been tested on either cloud yet.** Use `health_report.sh` or `health_report_aws.sh` for real work until it has. Once it's proven on both, it'll replace them.

# What the Scripts Do Not Do
- No system changes
- No service restarts
- No package installs
- No deletions
- No LEAPP commands
- No cloud API calls that alter the VM

They're read only. The only file they write is the final report. The metadata lookups only read from the local instance metadata service.

`rpm -Va` reads every packaged file on the system, so expect a few minutes of disk and CPU use while it runs. On burstable instances (Azure B-series, AWS t2/t3) that uses CPU credits.

# **How to Use**

Clone the repo:

```
git clone https://github.com/m-quintero/Linux-Health-Check.git
cd Linux-Health-Check
```

Make the scripts executable:

```
chmod +x health_report.sh health_report_aws.sh health_report_multicloud.sh
```

Run the one for your cloud as root:

```
sudo ./health_report.sh
```

```
sudo ./health_report_aws.sh
```

Or, to try the alpha on either cloud:

```
sudo ./health_report_multicloud.sh
```

Your report will be created at:

| Script | Report location |
|---|---|
| `health_report.sh` | `/root/health_report.txt` (overwritten each run) |
| `health_report_aws.sh` | `/root/health_report_<hostname>_<date>_<time>.txt` (one per run) |
| `health_report_multicloud.sh` | `/root/health_report_<hostname>_<date>_<time>.txt` (one per run) |

**Running through AWS SSM:** `health_report_aws.sh` and `health_report_multicloud.sh` print the full report to stdout when they finish, so they work with SSM Run Command (`AWS-RunShellScript`). The report is usually too long for the console output, so send the output to S3 with `--output-s3-bucket-name`. The upload uses the instance's own role, so the instance profile needs `s3:PutObject` on that bucket.

---

# **Sample Output (Real Example)**

Below are small pieces of the Azure report so you can see what the script produces. These samples were taken from an actual run. AWS samples will be added after a real run.

**System Identity:**

```
Static hostname: MyTestAzureVM
Operating System: Red Hat Enterprise Linux Server 7.9 (Maipo)
Kernel: Linux 3.10.0-1160.119.1.el7.x86_64
SELinux Mode:
Permissive
```

**Uptime and Load:**

```
up 25 days, load average: 0.90, 0.62, 0.77
```

**Disk Layout:**

```
/dev/sda2 32G total, 9.1G used, 23G available
/dev/sda1 497M total
/dev/sdb1 3.9G total
```

**Azure Metadata:**

```
"location":"USGovredacted",
"name":"MyTestAzureVM",
"vmSize":"Standard_B1ms",
"publisher":"RedHat"
```

**Failed Services:**

```
kdump.service
SplunkForwarder.service
```

**RPM Integrity:**

```
missing /opt/splunkforwarder/bin/splunk
missing /opt/splunkforwarder/etc/...
```

This kind of detail makes it easy to spot problems before an upgrade.

---

# **Versioning**

* v1.0 – Initial release (Azure)
* v2.0 – Added `health_report_aws.sh` for RHEL on AWS EC2, including GovCloud
* v3.0-alpha – Added `health_report_multicloud.sh`, one script for AWS & Azure (untested)


# **Contributing**

If y'all want to improve the scripts:

* Add checks
* Add new output sections
* Improve formatting
* Report bugs
* Submit pull requests

As Nike said, "JUST DO IT!"

---
