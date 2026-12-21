# AMI updates on AWS (Windows and Linux agents)

How to update the Windows and Linux AMIs that the TeamCity build agents launch from, driven
from a local checkout (including by Claude). The Linux image has its own section below.

Scripts:
[`ai/scripts/AWS/Ec2Windows.ps1`](../scripts/AWS/Ec2Windows.ps1) (instance control + remote
execution + capture) and
[`ai/scripts/AWS/Setup-AmiV9.ps1`](../scripts/AWS/Setup-AmiV9.ps1) (the content changes for
the current image).

## Inventory

Account `999145429263`, region `us-west-2`. Key pair `teamcity-chambm-maccoss`, security
group `sg-0175b412cb58a33d6`, subnet `subnet-0d6974ea88c0b50ec`.

| Instance | Id | Type | Purpose |
|---|---|---|---|
| TeamCityAMICreator | `i-08a7c32d788fa3c3e` | m6i.2xlarge | Normal AMI build box (~$0.38/hr) |
| TeamCityAMICreatorHuge | `i-08e51abfea038d4cc` | m7i.16xlarge | Same AMI, heavy builds (~$3.40/hr) |
| TeamCity Linux AMI creator | `i-007636c18cb6234c2` | m8i.2xlarge | Linux equivalent |

Published Windows AMIs, newest first:

- `ami-0b85c36a722bd2b75` — ...ramdisk **v9** (2026-07-30) — adds PowerShell 7 + .NET 8 SDK
- `ami-0302a16b404d175d8` — ...ramdisk **v8** (2026-03-11)
- `ami-0fe0196a10efa2d56` — ...ramdisk v7 - patched (2024-12-18)

Every image through v8 was captured from `TeamCityAMICreator` itself (verify with the
snapshot description: `Created by CreateImage(i-...)`). v9 broke that pattern deliberately —
see "Building a new image" below.

## Access model

**Use the `maccoss-chambm` profile, not the default.** Two identities are configured and
the difference decides whether anything works. Probed 2026-07-29:

| Action | `default` (`svc-teamcity-server`) | `maccoss-chambm` (`chambm`) |
|---|---|---|
| `ec2:Describe*` | yes | yes |
| `ec2:StartInstances` / `StopInstances` / `RebootInstances` | yes | yes |
| `ec2:CreateTags`, `ec2:ModifyInstanceAttribute` | yes | yes |
| `ec2:RunInstances`, `ec2:TerminateInstances`, `ec2:ModifyVolume` | not probed | yes |
| `ssm:SendCommand` / `GetCommandInvocation` / `DescribeInstanceInformation` | **no** | **yes** |
| `ec2:CreateImage` | **no** | **yes** |
| `ec2:GetPasswordData`, `ec2:GetConsoleOutput` | no | not probed |
| `iam:GetInstanceProfile` | no | no |

`Ec2Windows.ps1` defaults to `maccoss-chambm`; override with `-AwsProfile` or
`$env:AWS_PROFILE`. Everything the AMI workflow needs works under it.

The history is worth knowing so nobody re-investigates: in December 2024 Brian Connolly
granted Matt's **personal** IAM account SSM admin and installed the SSM agent on
`i-08a7c32d788fa3c3e`. Apparent "SSM is denied" findings are only ever the service account
being used by mistake. Brian's closing note on that thread: *"You need to submit that CLI
command as your IAM account and not the service IAM account."*

### Network

`sg-0175b412cb58a33d6` ("TeamCity Agents Peered") allows **all** protocols from a short
allowlist of individual developer IPs. Remote access works only from one of those
addresses. The subnet auto-assigns a public IP, so the address changes on every start —
never hardcode it.

## Remote command execution

**SSM Run Command is the path.** Verified end to end 2026-07-29/30: the agent reports
`Online` (v3.3.1345.0) and `AWS-RunPowerShellScript` returns stdout normally.

```powershell
pwsh -File ai\scripts\AWS\Ec2Windows.ps1 -Action Run -Command 'choco upgrade all -y'
pwsh -File ai\scripts\AWS\Ec2Windows.ps1 -Action Run -ScriptFile .\update-build-tools.ps1
```

Instances register **without an IAM instance profile** —
`describe-iam-instance-profile-associations` returns empty while
`describe-instance-information` shows `Online`, because the account uses SSM Default Host
Management. Do not "fix" the missing profile; nothing is broken.

### What running as SYSTEM does and does not prove

SSM executes as `NT AUTHORITY\SYSTEM`, but the TeamCity agents run as **Administrator**.
That difference produced several dead ends worth recognising on sight, none of which were
defects in the image:

| Symptom under SSM/SYSTEM | Cause | Why the agents are unaffected |
|---|---|---|
| `CSC error CS0006` — NuGet metadata files "could not be found" under `system32\config\systemprofile\.nuget` | 32-bit MSBuild's writes are WOW64-redirected to `SysWOW64`, while 64-bit `csc` is handed the literal `System32` path | Administrator has a real profile; no redirection |
| `NU1101` — "no packages exist in source(s): Microsoft Visual Studio Offline Packages" | SYSTEM's `NuGet.Config` has an empty `<packageSources>` | Administrator's config has nuget.org |
| `InvalidOperationException: Showing a modal dialog box ... not in UserInteractive mode` | Session 0 isolation; no desktop | The TC agents have an interactive desktop |

The last one is a hard ceiling: **Skyline perf/tutorial tests are functional UI tests and
cannot be run over SSM at all.** Remote execution can prove they build, stage and launch;
only a real agent (or an RDP session) can run them.

## Building a new image

v9 was **not** built by mutating `TeamCityAMICreator`. It was built by launching a fresh
instance from the previous image, applying a script, and capturing that. Prefer this: the
golden-master approach has no rollback, serialises everyone onto one box, and silently
accumulates undocumented drift.

```powershell
$ec2 = 'C:\dev\pwiz\ai\scripts\AWS\Ec2Windows.ps1'
$p   = 'maccoss-chambm'

# 1. launch from the previous image with the root size you want
aws ec2 run-instances --profile $p --image-id <previous-ami> --count 1 `
    --instance-type m6i.2xlarge --key-name teamcity-chambm-maccoss `
    --security-group-ids sg-0175b412cb58a33d6 --subnet-id subnet-0d6974ea88c0b50ec `
    --block-device-mappings '[{"DeviceName":"/dev/sda1","Ebs":{"VolumeSize":150,"VolumeType":"gp3","DeleteOnTermination":true}}]' `
    --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=TeamCityAMICreator-vNbuild}]'

# 2. apply the content changes (idempotent; ends with a PASS/FAIL verification block)
pwsh -File $ec2 -Action Run -Instance <id> -ScriptFile ai\scripts\AWS\Setup-AmiV9.ps1

# 3. the partition inherits the SNAPSHOT's size, so extend it to the new volume size
#    (rescan + Resize-Partition; see the script in step 2's sibling scratch or do it inline)

# 4. capture, then throw the instance away
pwsh -File $ec2 -Action Stop    -Instance <id>
pwsh -File $ec2 -Action Capture -Instance <id> -ImageName '...ramdisk v10'
aws ec2 terminate-instances --profile $p --instance-ids <id>
```

`Capture` refuses a non-stopped instance and refuses to reuse an existing image name, then
polls until the image is `available` (a large Windows image takes well over the AWS CLI
waiter's 10-minute limit, so the script polls on its own clock).

Terminating the build instance is safe: the AMI and its snapshot are independent objects
and survive.

Afterwards, point the TeamCity agent cloud image at the new AMI in TeamCity's own
configuration — none of this touches TeamCity.

### Sizing

**Root volume size in an AMI is a floor, not a ceiling.** A cloud profile can launch agents
with a *larger* root than the image specifies (verified: a 150 GB v9 launched at 200 GB),
but never smaller — EBS requires a volume created from a snapshot to be at least the
snapshot's original size, and volumes cannot shrink. So keep the captured image modest and
size the agents at launch.

Measured requirements for the Osprey perf/regression config on a v9-derived box:

| Item | Size |
|---|---|
| Base image content | ~79 GB |
| `osprey-testfiles-mzML-v2` extracted + derived | ~41 GB (14 GB zip + 27 GB extracted) |
| Astral mode-3 scratch (stages inputs **by copy**) | ~37 GB peak |

`pwiz_tools/Osprey/Regression/TEAMCITY-CONFIG.md` quotes "~55 GB free"; that is optimistic
for the Astral HPC-chain leg. 100 GB cannot finish the run at all; 150 GB is marginal;
200 GB is comfortable.

**RAM is the tighter constraint.** m6i.2xlarge has 31.5 GB and only 8 vCPUs, and the image
carries a **20 GB ImDisk RAM disk on `Z:`** (dynamically allocated, so it consumes RAM as
used). `TEMP` is `Z:\Temp`, and the Skyline perf harness downloads test data to
`z:\download` — i.e. into RAM. Observed during an Osprey Astral run: a single Osprey
process at 15.85 GB working set and commit at 38.54 of 42.83 GB (90%), with straight-through
wall time swinging 8:39 / 51:42 / 53:26 across runs on identical data with byte-identical
output. Anything memory- or timing-sensitive wants a larger instance type, not a bigger
disk.

## Perf-test data must not persist on agents

The datasets are re-acquired per run and are deliberately not baked into the image.
`scripts/misc/tc-perftests.bat` (master) enforces this:

```bat
IF "%USERNAME%" neq "maccoss-teamcity" set SKYLINE_DOWNLOAD_PATH=z:\download
IF "%USERNAME%" equ "maccoss-teamcity" set SKYLINE_DOWNLOAD_FROM_S3=0
```

So S3 download is the default and is disabled only for the persistent TCA1 agent; AWS
agents pull from the S3 mirror into the RAM disk, and the script wipes
`%SKYLINE_DOWNLOAD_PATH%` and `z:\Temp` after **every** test.

`SKYLINE_DOWNLOAD_PATH` is the override for where data lands
(`PathEx.GetDownloadsPath()` / `Regression\RegressionData.ps1:35`); it does not control the
source. If you run a perf harness by hand without setting it, data lands in the invoking
account's Downloads folder — under SSM that is the SYSTEM profile — and must be deleted
before any capture.

## net8 Skyline

The `ProteoWizard_SkylineWindowsNetPerfTutorialTests` config is the **net8** port
(branch `Skyline/work/20260612_net8_port`), which is why it needs exactly what v9 adds:

- `pwsh` — `Stage-Net8Tests.ps1`, and `tctest.bat` invokes `pwsh` directly (project standard,
  no `powershell.exe` fallback)
- .NET 8 SDK — `dotnet build -f net8.0-windows`

Entry points on that branch are `pwiz_tools/Skyline/build.bat` and
`pwiz_tools/Skyline/tc-perftests.bat` (master's perf entry point is
`scripts/misc/tc-perftests.bat` — different file, different suite). `tc-perftests.bat`
honours `SKYLINE_TEST_ARGS` to run a single test instead of the two full suites.

Verified on v9 (2026-07-30): the net8 tree builds with **0 errors** including the vendor
readers under `--i-agree-to-the-vendor-licenses`, stages all four projects, and launches
`TestRunner.exe`. Test execution itself needs an interactive desktop (see above).

## WinRM fallback — currently not working

Only relevant if SSM becomes unavailable. The stock image exposes **RDP only**; 5985/5986
and 22 are closed.

`-Action EnableWinRM` stages an EC2 user-data boot script that enables WinRM over HTTPS
with a self-signed cert and opens 5986. It is marked `<persist>true</persist>` because
Windows will not re-run one-shot user data on an instance that has already booted, and
these instances are years old.

**It does not work on this image.** `describe-instance-attribute` confirms the payload is
stored and the instance boots with RDP reachable, but 5986 never opens — the user data
appears never to execute, plausible for a hand-built AMI whose EC2Launch state was never
reset. `GetConsoleOutput` is denied, so there is no remote way to confirm.

To resolve, RDP in and either read
`C:\ProgramData\Amazon\EC2Launch\log\agent.log` (v2) /
`C:\ProgramData\Amazon\EC2-Windows\Launch\Log\UserdataExecution.log` (v1), or skip user data
entirely and enable WinRM from an elevated prompt (the config persists in the OS):

```powershell
Enable-PSRemoting -Force -SkipNetworkProfileCheck
$cert = New-SelfSignedCertificate -DnsName $env:COMPUTERNAME -CertStoreLocation Cert:\LocalMachine\My
New-Item -Path WSMan:\localhost\Listener -Transport HTTPS -Address * `
    -CertificateThumbPrint $cert.Thumbprint -Force
New-NetFirewallRule -Name 'WinRM-HTTPS-In' -DisplayName 'WinRM over HTTPS (5986)' `
    -Enabled True -Direction Inbound -Protocol TCP -LocalPort 5986 -Action Allow
Set-Service -Name WinRM -StartupType Automatic
Restart-Service WinRM
```

Then run `-Action ClearBoot` to drop the staged user data. Note that enabling WinRM changes
OS state that **does** survive into a later capture; `ClearBoot` removes the user data, not
the listener.

Authentication needs the Administrator password. `ec2:GetPasswordData` is denied and these
AMIs were never sysprepped, so EC2 holds no password blob — supply the image's own password
once and it is cached with DPAPI for the current user:

```powershell
$c = Get-Credential Administrator
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.claude-tools\ec2-windows" | Out-Null
$c | Export-Clixml "$env:USERPROFILE\.claude-tools\ec2-windows\<instance-id>.xml"
```

## Linux agent image (pwiz-linux)

The `pwiz-linux` cloud image (TeamCity profile `amazon-9`, image id `pwiz-linux`, agent type
831) serves Core Linux x86_64, Osprey Linux .NET and the Docker/Wine container builds.

| AMI | Date | Notes |
|---|---|---|
| `ami-0d80c1268d2fd8620` **v11** | 2026-12-18 | `Ubuntu 22.04 Java21/Docker/gcc/cmake/dotnet8-10 v11`. v10 rebuilt from fresh Canonical jammy 20261218, plus `net.ipv4.tcp_retries2 = 6` (see "Why v10 still dropped builds") |
| `ami-0c7eac4f08469a032` v10 | 2026-12-17 | `Ubuntu 22.04 Java21/Docker/gcc/cmake/dotnet8-10 v10`. Fresh Canonical jammy 20261211 + [`Setup-LinuxAmiV10.sh`](../scripts/AWS/Setup-LinuxAmiV10.sh); adds cmake 3.22, .NET 8+10 SDKs, pwsh 7.6, TC agent 2026.3-268273; no auto-updates; 120 GB root |
| `ami-0070d3b6582cdf6a8` v9 | 2026-07-31 | v8 (20.04) upgraded in place to 22.04 on `linux-ubuntu22-upgrade-test` |
| `ami-0e8cc0a9a81d1a6ef` v8 | 2026-07-30 | Ubuntu 20.04 |

### Why v9 dropped builds ("Could not connect to build agent")

151 of 500 builds on pwiz-linux agents between 2026-11-01 and 2026-12-17 ended with
"Could not connect to build agent". Diagnosed on a live agent (`i-030b42cf1a6aa1c53`):

1. v9 was captured with `unattended-upgrades` enabled and a package set 5 months stale.
2. About 20 minutes after boot, while the agent was already taking builds,
   `apt-daily-upgrade` upgraded ~200 packages, including **openjdk-21** (the agent's own JVM),
   systemd, dbus, libc6 and git.
3. Once the JDK was replaced, the running agent JVM could not launch **any** process. The
   agent log shows `Failed to exec spawn helper ... Spawn helper ran into JDK version mismatch
   ... Restart JVM, especially after in-place JDK updates` for git, `/bin/sh`, `hostname`.
   The agent then timed out talking to the server and every build sent to it failed.

So the failure depended on timing: a build that landed in an agent's first ~35 minutes was
exposed to it. The rule that follows: **the image must be fully patched at capture time and must never
change packages under a running agent.** To take security updates, rebuild the image (the
script makes that a ~30-minute job); never re-enable unattended upgrades.

### Why v10 still dropped builds - idle connections silently dropped by the server's front end

v10 fixed the JDK problem (0 spawn-helper errors, 0 package changes after boot on its agents)
but "Could not connect to build agent" continued at a lower rate. All 163 such cancellations
between 2026-12-10 and 12-18 were on pwiz-linux agents; none on pwiz-windows agents in the
same subnet and security group, or on LabKey's Linux agents.

- **Signature (agent log of canceled build 4316465):** `Posting result for command: "runBuild"`
  with no `Finished posting result` (normally ~30 ms later); the server cancels ~90 s after
  start; the agent then re-registers and is told `My running build ... is obsolete`.
- **Cause, measured from this subnet (2026-12-18):** a TLS connection to `teamcity.int.labkey.org`
  (172.30.168.20, one hop over peering, PMTU 9001; responds HTTP/2 with `teamcity-node-id`)
  still works after 200 s idle but gets **no response at all after 400 s idle** - the flow is
  dropped silently, no RST. Consistent with an AWS NLB's 350 s TCP idle timeout. An agent
  request on such a pooled connection retransmits for many minutes under Linux's default
  `tcp_retries2 = 15`; the agent's own ~60 s read timeout fires after the server's ~90 s window.
- **Mitigation in v11:** `net.ipv4.tcp_retries2 = 6` (`/etc/sysctl.d/90-pwiz-tcp-retries.conf`).
  A request on a dead connection then fails in 26.7 s (measured on the image) and the agent's
  retry on a fresh connection lands in time (it already retries: one log shows an error and a
  successful re-post 3 s later). Trade-off: any connection silent for ~25 s is reset instead of
  waited out.
- **Real fix (server side, LabKey's infrastructure):** raise the load balancer's idle timeout
  (NLB allows up to 6000 s) or make it reset idle flows instead of dropping them.
- **Not the cause:** MTU (8972-byte DF pings pass), server load. The agents also show large
  `bw_in_allowance_exceeded` counts (up to 223k packets) during heavy transfers - real packet
  loss, but idle agents showed none and it does not explain the idle-connection stalls.

### Building the Linux image

From a fresh Canonical image, not the previous AMI: the v9 lineage carried 20.04-era
residue (gcc/g++ alternatives pointed at gcc-4.9 from xenial packages, a baked agent
`authorizationToken`, a hostname and machine-id shared by every agent).

```bash
p=maccoss-chambm
base=$(aws ec2 describe-images --profile $p --owners 099720109477 \
  --filters 'Name=name,Values=ubuntu/images/hvm-ssd*/ubuntu-jammy-22.04-amd64-server-*' \
  --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
aws ec2 run-instances --profile $p --image-id $base --instance-type m8i.2xlarge \
  --key-name teamcity-chambm-maccoss --security-group-ids sg-0175b412cb58a33d6 \
  --subnet-id subnet-0d6974ea88c0b50ec \
  --block-device-mappings '[{"DeviceName":"/dev/sda1","Ebs":{"VolumeSize":120,"VolumeType":"gp3"}}]' \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=TeamCityLinuxAMI-vNbuild}]'
# then over SSM (AWS-RunShellScript, as root):
#   Setup-LinuxAmiV10.sh              provision + verify (exit code = failed checks)
#   reboot; Setup-LinuxAmiV10.sh --verify
#   Setup-LinuxAmiV10.sh --finalize   immediately before stop + create-image
```

- Canonical images run SSM out of the box (Default Host Management); no instance profile needed.
- SSM returns only the first 24 KB of stdout, so apt noise hides the verification block.
  Re-run with `--verify` to read it.
- **Do not let the agent start on the build instance.** On boot it registers with the server
  as an unauthorized agent and writes the server-assigned name/token into
  `buildAgent.properties` (happened once during v10: agent 828377 `ip-10-211-8-26`). The
  script keeps `teamcityagent.service` disabled; `--finalize` rewrites the properties file,
  removes logs/work/system dirs and enables the unit as its last step, so stop the instance
  right after it and never reboot it again before capture.
- `--finalize` runs `cloud-init clean --machine-id` and deletes SSH host keys, so each
  launched agent gets its own identity.
- When inspecting an old image, attach a volume made from its snapshot. Detach it before
  rebooting: both roots carry `LABEL=cloudimg-rootfs`.
- From Git Bash, set `MSYS_NO_PATHCONV=1` for `attach-volume --device /dev/sdf`.
- AMI names reject `+` and `,`.
- Smoke-test an image without registering an agent by pointing the agent at a server that
  cannot exist, in user data:
  ```yaml
  #cloud-config
  bootcmd:
    - [sed, -i, 's#^serverUrl=.*#serverUrl=https://agent-disabled.invalid#', /home/teamcity/agent/conf/buildAgent.properties]
  ```
  then `systemctl disable --now teamcityagent` over SSM first thing. **Do not rely on
  `systemctl mask --runtime`**: the runtime mask lives in `/run/systemd/system`, which the
  unit file in `/etc/systemd/system` outranks, so the unit stays `enabled` and starts. That is
  how two test boxes registered as unauthorized agents on 2026-12-17 (828377 and 828385).
- This dev box's IP is not on `sg-0175b412cb58a33d6`'s allowlist (SSH times out). Move files
  onto a test instance over SSM instead: base64 chunks appended by `AWS-RunShellScript`
  (~90 KB per command, ~2 s each; a 6 MB file takes ~3 minutes).

### Mascot (MascotShim) on Linux - not an image problem

v10 has what MascotShim's cmake build needs (cmake >= 3.20, make, C++17 g++ 11 as `c++`;
v9's `c++` was g++-4.9). msparser 3.2 needs `libcurl.so.4`; MascotShim ships its own stub of
the 16 functions it imports (`curl_stub.c`), so no system libcurl4 is required.

**Resolved on branch `Skyline/work/20261217_msparser32`** by moving to msparser 3.2 and
linking its shared `libmsparser.so.1` (no SONAME: linked as `-l:libmsparser.so.1`, found via
`$ORIGIN`, shipped next to `libMascotShim.so`). All 15 Mascot tests pass on Windows and on a
v10 instance. History - with msparser 3.1 on master the build failed for two reasons:

1. `MascotShim/CMakeLists.txt` never defines `__LINUX64__`, which `msparser_lim.hpp` needs
   to typedef `INT64`/`UINT64` (`'INT64' does not name a type`). One line fixes it:
   `target_compile_definitions(MascotShim PRIVATE __LINUX64__)` in the non-MSVC branch
   (the old bjam build passed it as `cxxflags=-D__LINUX64__`).
2. With that fixed, the link fails: the Linux msparser 3.1 distribution ships only a static
   `libmsparser.a` built **without -fPIC** (~105k `R_X86_64_32/32S` relocations; no `.so`), so
   it cannot be linked into `libMascotShim.so` at all. It can be linked into an executable,
   which is what the C++-era build did.
- AMI names reject `+` and `,`.
- Smoke-test an image without registering an agent by pointing the agent at a server that
  cannot exist, in user data:
  ```yaml
  #cloud-config
  bootcmd:
    - [sed, -i, 's#^serverUrl=.*#serverUrl=https://agent-disabled.invalid#', /home/teamcity/agent/conf/buildAgent.properties]
  ```
  then `systemctl disable --now teamcityagent` over SSM first thing. **Do not rely on
  `systemctl mask --runtime`**: the runtime mask lives in `/run/systemd/system`, which the
  unit file in `/etc/systemd/system` outranks, so the unit stays `enabled` and starts. That is
  how two test boxes registered as unauthorized agents on 2026-12-17 (828377 and 828385).
- This dev box's IP is not on `sg-0175b412cb58a33d6`'s allowlist (SSH times out). Move files
  onto a test instance over SSM instead: base64 chunks appended by `AWS-RunShellScript`
  (~90 KB per command, ~2 s each; a 6 MB file takes ~3 minutes).

### Mascot (MascotShim) on Linux - not an image problem

v10 has what MascotShim's cmake build needs (cmake >= 3.20, make, C++17 g++ 11 as `c++`;
v9's `c++` was g++-4.9). msparser 3.2 needs `libcurl.so.4`; MascotShim ships its own stub of
the 16 functions it imports (`curl_stub.c`), so no system libcurl4 is required.

**Resolved on branch `Skyline/work/20261217_msparser32`** by moving to msparser 3.2 and
linking its shared `libmsparser.so.1` (no SONAME: linked as `-l:libmsparser.so.1`, found via
`$ORIGIN`, shipped next to `libMascotShim.so`). All 15 Mascot tests pass on Windows and on a
v10 instance. History - with msparser 3.1 on master the build failed for two reasons:

1. `MascotShim/CMakeLists.txt` never defines `__LINUX64__`, which `msparser_lim.hpp` needs
   to typedef `INT64`/`UINT64` (`'INT64' does not name a type`). One line fixes it:
   `target_compile_definitions(MascotShim PRIVATE __LINUX64__)` in the non-MSVC branch
   (the old bjam build passed it as `cxxflags=-D__LINUX64__`).
2. With that fixed, the link fails: the Linux msparser 3.1 distribution ships only a static
   `libmsparser.a` built **without -fPIC** (~105k `R_X86_64_32/32S` relocations; no `.so`), so
   it cannot be linked into `libMascotShim.so` at all. It can be linked into an executable,
   which is what the C++-era build did.

## Linux agent image (pwiz-linux)

The `pwiz-linux` cloud image (TeamCity profile `amazon-9`, image id `pwiz-linux`, agent type
831) serves Core Linux x86_64, Osprey Linux .NET and the Docker/Wine container builds.

| AMI | Date | Notes |
|---|---|---|
| `ami-0c7eac4f08469a032` **v10** | 2026-12-17 | `Ubuntu 22.04 Java21/Docker/gcc/cmake/dotnet8-10 v10`. Fresh Canonical jammy 20261211 + [`Setup-LinuxAmiV10.sh`](../scripts/AWS/Setup-LinuxAmiV10.sh); adds cmake 3.22, .NET 8+10 SDKs, pwsh 7.6, TC agent 2026.3-268273; no auto-updates; 120 GB root |
| `ami-0070d3b6582cdf6a8` v9 | 2026-07-31 | v8 (20.04) upgraded in place to 22.04 on `linux-ubuntu22-upgrade-test` |
| `ami-0e8cc0a9a81d1a6ef` v8 | 2026-07-30 | Ubuntu 20.04 |

### Why v9 dropped builds ("Could not connect to build agent")

151 of 500 builds on pwiz-linux agents between 2026-11-01 and 2026-12-17 ended with
"Could not connect to build agent". Diagnosed on a live agent (`i-030b42cf1a6aa1c53`):

1. v9 was captured with `unattended-upgrades` enabled and a package set 5 months stale.
2. About 20 minutes after boot, while the agent was already taking builds,
   `apt-daily-upgrade` upgraded ~200 packages, including **openjdk-21** (the agent's own JVM),
   systemd, dbus, libc6 and git.
3. Once the JDK was replaced, the running agent JVM could not launch **any** process. The
   agent log shows `Failed to exec spawn helper ... Spawn helper ran into JDK version mismatch
   ... Restart JVM, especially after in-place JDK updates` for git, `/bin/sh`, `hostname`.
   The agent then timed out talking to the server and every build sent to it failed.

So the failure depended on timing: a build that landed in an agent's first ~35 minutes was
exposed to it. The rule that follows: **the image must be fully patched at capture time and must never
change packages under a running agent.** To take security updates, rebuild the image (the
script makes that a ~30-minute job); never re-enable unattended upgrades.

### Building the Linux image

From a fresh Canonical image, not the previous AMI: the v9 lineage carried 20.04-era
residue (gcc/g++ alternatives pointed at gcc-4.9 from xenial packages, a baked agent
`authorizationToken`, a hostname and machine-id shared by every agent).

```bash
p=maccoss-chambm
base=$(aws ec2 describe-images --profile $p --owners 099720109477 \
  --filters 'Name=name,Values=ubuntu/images/hvm-ssd*/ubuntu-jammy-22.04-amd64-server-*' \
  --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
aws ec2 run-instances --profile $p --image-id $base --instance-type m8i.2xlarge \
  --key-name teamcity-chambm-maccoss --security-group-ids sg-0175b412cb58a33d6 \
  --subnet-id subnet-0d6974ea88c0b50ec \
  --block-device-mappings '[{"DeviceName":"/dev/sda1","Ebs":{"VolumeSize":120,"VolumeType":"gp3"}}]' \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=TeamCityLinuxAMI-vNbuild}]'
# then over SSM (AWS-RunShellScript, as root):
#   Setup-LinuxAmiV10.sh              provision + verify (exit code = failed checks)
#   reboot; Setup-LinuxAmiV10.sh --verify
#   Setup-LinuxAmiV10.sh --finalize   immediately before stop + create-image
```

- Canonical images run SSM out of the box (Default Host Management); no instance profile needed.
- SSM returns only the first 24 KB of stdout, so apt noise hides the verification block.
  Re-run with `--verify` to read it.
- **Do not let the agent start on the build instance.** On boot it registers with the server
  as an unauthorized agent and writes the server-assigned name/token into
  `buildAgent.properties` (happened once during v10: agent 828377 `ip-10-211-8-26`). The
  script keeps `teamcityagent.service` disabled; `--finalize` rewrites the properties file,
  removes logs/work/system dirs and enables the unit as its last step, so stop the instance
  right after it and never reboot it again before capture.
- `--finalize` runs `cloud-init clean --machine-id` and deletes SSH host keys, so each
  launched agent gets its own identity.
- When inspecting an old image, attach a volume made from its snapshot. Detach it before
  rebooting: both roots carry `LABEL=cloudimg-rootfs`.
- From Git Bash, set `MSYS_NO_PATHCONV=1` for `attach-volume --device /dev/sdf`.

## Prior art: the AWS-UpdateWindowsAmi dead end

Brian evaluated AWS's turnkey patching runbook in December 2024:

```bash
aws ssm start-automation-execution \
    --document-name="AWS-UpdateWindowsAmi" \
    --parameters SourceAmiId='ami-07f64fe1ae8677a7d',IamInstanceProfileName='mc-SSMInstanceProfile',\
AutomationAssumeRole='arn:aws:iam::999145429263:role/mc-AmazonSSMAutomationRole',\
TargetAmiName='...',InstanceType='m6i.2xlarge',SubnetId='subnet-0d6974ea88c0b50ec',\
SecurityGroupIds='sg-0175b412cb58a33d6'
```

It fails at the second step because `%TEMP%` is on the ramdisk, as do several nested
runbooks. `TEMP`/`TMP` cannot be overridden for a runbook execution.

Probed 2026-07-29: `TEMP` is `Z:\Temp`, the drive exists and is writable, so a ramdisk
`TEMP` is fine *within* one command. What defeats the runbook is that it **reboots between
steps** and ramdisk contents do not survive, so anything staged by step 1 is gone by step 2.
Single-shot Run Command never hits this.

A failed execution also leaves its instance running — check for strays. More to the point,
the runbook builds an image end to end with no opportunity to install anything else, which
is not what this workflow needs. Treat it as investigated and rejected.

## Gotchas

- **`modify-instance-attribute --user-data` needs base64**, and clearing it needs an
  explicit `Value=` (a bare `--attribute userData` is rejected with `MissingParameter`).
  Unlike `run-instances` it will not encode a `file://` payload, and a raw `<powershell>`
  block trips the shorthand parser on the first `<`.
- **User data can only be changed while stopped.**
- **A resized volume stays `optimizing` for a while** and I/O is degraded meanwhile — do not
  trust perf numbers taken during that window (`describe-volumes-modifications`).
- **Extending a volume does not extend the partition.** Rescan the disk and
  `Resize-Partition`, or the extra space is invisible to Windows.
- **Deleting `C:\ProgramData\Microsoft\VisualStudio\Packages` breaks Visual Studio
  discovery.** It looks like a download cache but also holds `_Instances\<id>\state.json`,
  the installer's instance registry. Without it VS still runs but `vswhere` finds nothing,
  so any build that locates MSBuild that way fails — and `vs_installer repair` cannot fix
  it (exit 87: no instance to repair). Recover by copying `_Instances` back from a snapshot
  of a known-good volume.
- **`git gc` on the checkouts is not worth it** — measured 0.29 GB across both repos while
  transiently using more than it freed.
- **The AWS CLI dies with a `charmap` codec error** on output containing non-cp1252
  characters; set `PYTHONIOENCODING=utf-8` (`Ec2Windows.ps1` does).
- **Cost.** m6i.2xlarge ~$0.38/hr; gp3 storage $0.08/GB-month applies to stopped instances
  too. Stop when finished and terminate throwaway build instances.
