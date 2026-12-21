#!/bin/bash
# Setup-LinuxAmiV10.sh - provisions a FRESH Canonical Ubuntu 22.04 instance into the
# pwiz-linux TeamCity cloud-agent image ("Ubuntu 22.04 Java21/Docker/gcc/cmake/dotnet8-10 v11").
#
# Run as root (SSM AWS-RunShellScript runs as root). Idempotent: safe to re-run.
# Ends with a PASS/FAIL verification block; exit code is the number of failures.
#
# Why v10 exists (2026-12-17): v9 was a 20.04 image upgraded in place to 22.04, captured with
# unattended-upgrades enabled and a package set 5 months stale. Every fresh agent spent its first
# ~35 minutes running apt-daily-upgrade WHILE TAKING BUILDS; the openjdk-21 upgrade replaced the
# JDK under the running agent JVM, after which the JVM's spawn helper refused to launch anything
# ("Failed to exec spawn helper ... JDK version mismatch") - git, /bin/sh, even hostname - and
# TeamCity failed the build as "Could not connect to build agent" (151 of 500 pwiz-linux builds
# since 2026-11-01). The cure is an image that is fully patched at capture time and never changes
# packages underneath a running agent. Rebuild the image to take updates; do not re-enable them.
#
# Why v11 (2026-12-18): v10 still lost builds to "Could not connect to build agent", for a second
# reason. Whatever fronts teamcity.int.labkey.org silently drops TCP flows idle for somewhere
# between 200 and 400 s (no RST; measured from this subnet). When the agent posts its runBuild
# confirmation on such a pooled connection, Linux's default tcp_retries2=15 keeps retransmitting
# for many minutes, the agent's request stalls ~70 s, and the server cancels the build at ~90 s.
# tcp_retries2=6 makes a dead connection fail in ~27 s (measured), so the agent's retry on a fresh
# connection lands inside the server's window. The real fix is on the server side (raise the load
# balancer idle timeout or have it reset idle flows); this is the agent-side mitigation.
#
# Usage (from a dev box):
#   aws ssm send-command --document-name AWS-RunShellScript ... (see ai/docs/aws-ami-updates.md)
# Phase 1 (default) installs everything; reboot; then run with --finalize just before capture.

set -uo pipefail
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l
APT="apt-get -y -q -o DPkg::Lock::Timeout=900 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"

TC_SERVER_URL="${TC_SERVER_URL:-https://teamcity.int.labkey.org}"
AGENT_HOME=/home/teamcity/agent
JAVA_HOME_21=/usr/lib/jvm/java-21-openjdk-amd64
DOTNET_ROOT=/usr/share/dotnet
DOTNET_CHANNELS="8.0 10.0"          # 10.0: master global.json; 8.0: older branches
PWSH_SERIES="7.6"                   # Osprey tcbuild.sh installs 7.6.* if pwsh is missing

log() { echo "=== $(date -u +%H:%M:%S) $*"; }

provision() {
    # ---- 1. stop the automatic-update machinery FIRST (it may be running on first boot) ----
    log "disabling unattended upgrades / apt timers"
    systemctl stop unattended-upgrades.service apt-daily.service apt-daily-upgrade.service 2>/dev/null
    systemctl mask apt-daily.timer apt-daily-upgrade.timer apt-daily.service apt-daily-upgrade.service
    cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "0";
APT::Periodic::Download-Upgradeable-Packages "0";
APT::Periodic::AutocleanInterval "0";
APT::Periodic::Unattended-Upgrade "0";
EOF
    $APT purge unattended-upgrades update-notifier-common || true

    # needrestart: never restart services on its own (a restart of the agent mid-build is a failure)
    mkdir -p /etc/needrestart/conf.d
    echo "\$nrconf{restart} = 'l';" > /etc/needrestart/conf.d/90-pwiz-no-autorestart.conf

    # Fail dead TCP connections fast (~27 s instead of many minutes): see "Why v11" above.
    cat > /etc/sysctl.d/90-pwiz-tcp-retries.conf <<'EOF'
# The TeamCity server's front end silently drops idle TCP flows. With the default of 15, an agent
# request on such a connection hangs past the server's ~90 s build-start window and the build is
# canceled as "Could not connect to build agent". 6 fails the connection in ~27 s so the agent's
# retry on a new connection succeeds in time.
net.ipv4.tcp_retries2 = 6
EOF
    sysctl -p /etc/sysctl.d/90-pwiz-tcp-retries.conf

    # ---- 2. bring the base fully up to date (this is the ONLY time packages change) ----
    log "dist-upgrade"
    apt-mark unhold 'openjdk-21-*' >/dev/null 2>&1 || true
    $APT update
    $APT dist-upgrade

    # ---- 3. packages ----
    log "installing packages"
    $APT install \
        build-essential gcc-9 g++-9 cmake make ninja-build pkg-config \
        git curl wget ca-certificates gnupg jq unzip zip p7zip-full pigz zstd xz-utils bzip2 rsync file patch bc \
        openjdk-21-jdk-headless openjdk-17-jdk-headless openjdk-11-jdk-headless \
        python3 python3-pip python3-venv \
        docker.io fuse3 libicu70 \
        htop tmux strace
    # Default compilers stay Ubuntu's gcc/g++-11 (C++17 - MascotShim needs it). v9 had the
    # gcc/g++ alternatives pointed at gcc-4.9, a leftover of the old 20.04/xenial lineage.
    update-alternatives --remove-all gcc >/dev/null 2>&1 || true
    update-alternatives --remove-all g++ >/dev/null 2>&1 || true
    update-alternatives --set java "$JAVA_HOME_21/bin/java"
    update-alternatives --set javac "$JAVA_HOME_21/bin/javac"
    # The agent JVM runs on this JDK. It must never be replaced under a running agent.
    apt-mark hold openjdk-21-jdk-headless openjdk-21-jre-headless >/dev/null
    $APT autoremove --purge
    $APT clean

    # ---- 4. snaps: keep only what is needed, and never auto-refresh ----
    log "snaps"
    snap remove --purge lxd 2>/dev/null || true
    snap refresh --hold 2>/dev/null || snap set system refresh.hold=forever

    # ---- 5. .NET SDKs (system-wide, same place v9 used) + PowerShell ----
    log ".NET SDKs"
    curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
    for ch in $DOTNET_CHANNELS; do
        bash /tmp/dotnet-install.sh --channel "$ch" --install-dir "$DOTNET_ROOT" --no-path || echo "WARN dotnet $ch install failed"
    done
    ln -sf "$DOTNET_ROOT/dotnet" /usr/bin/dotnet
    cat > /etc/profile.d/dotnet.sh <<EOF
export DOTNET_ROOT=$DOTNET_ROOT
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_NOLOGO=1
EOF

    log "PowerShell $PWSH_SERIES"
    if ! pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>/dev/null | grep -q "^$PWSH_SERIES\."; then
        local url
        url=$(curl -fsSL "https://api.github.com/repos/PowerShell/PowerShell/releases?per_page=40" \
            | jq -r --arg s "v$PWSH_SERIES." '[.[] | select(.prerelease|not) | select(.tag_name|startswith($s))][0].assets[] | select(.name|test("deb_amd64\\.deb$")) | .browser_download_url' | head -1)
        if [ -n "$url" ]; then
            curl -fsSL "$url" -o /tmp/pwsh.deb && $APT install /tmp/pwsh.deb && rm -f /tmp/pwsh.deb
        else
            echo "WARN could not find a PowerShell $PWSH_SERIES .deb"
        fi
    fi

    # ---- 6. teamcity user + agent ----
    log "teamcity agent"
    id teamcity >/dev/null 2>&1 || useradd -m -s /bin/bash teamcity
    usermod -aG docker teamcity
    if [ ! -f "$AGENT_HOME/bin/agent.sh" ]; then
        curl -fsSL "$TC_SERVER_URL/update/buildAgentFull.zip" -o /tmp/buildAgentFull.zip
        mkdir -p "$AGENT_HOME"
        unzip -q -o /tmp/buildAgentFull.zip -d "$AGENT_HOME"
        rm -f /tmp/buildAgentFull.zip
    fi
    write_agent_properties
    chmod +x "$AGENT_HOME"/bin/*.sh
    chown -R teamcity:teamcity /home/teamcity
    grep -q JAVA_HOME /home/teamcity/.bashrc || echo "export JAVA_HOME=$JAVA_HOME_21" >> /home/teamcity/.bashrc

    cat > /etc/systemd/system/teamcityagent.service <<EOF
[Unit]
Description=TeamCity Build Agent
Wants=network-online.target
After=network-online.target docker.service

[Service]
Type=oneshot
Environment="JAVA_HOME=$JAVA_HOME_21"
Environment="DOTNET_ROOT=$DOTNET_ROOT"
Environment="DOTNET_CLI_TELEMETRY_OPTOUT=1"
User=teamcity
Group=teamcity
LimitNOFILE=65536
ExecStart=$AGENT_HOME/bin/agent.sh start
ExecStop=-$AGENT_HOME/bin/agent.sh stop
# JetBrains' documented unit: agent.sh starts a child and exits; upgrade maps SIGTERM to 143
RemainAfterExit=yes
SuccessExitStatus=0 143
TimeoutStopSec=120

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable docker.service
    # The agent must NOT run on the build instance: on any boot it registers with the server as
    # an unauthorized agent (seen 2026-12-17: agent 828377 'ip-10-211-8-26') and writes the
    # server-assigned name and token into buildAgent.properties. Keep it disabled until
    # --finalize, which enables it as the last step before capture.
    systemctl disable teamcityagent.service 2>/dev/null || true
    systemctl stop teamcityagent.service 2>/dev/null || true
}

write_agent_properties() {
    # Cloud agents take their name and server from EC2 user data via the Amazon plugin;
    # this file only needs to be a valid default. No name and no authorizationToken baked in.
    cat > "$AGENT_HOME/conf/buildAgent.properties" <<EOF
serverUrl=$TC_SERVER_URL
name=
workDir=../work
tempDir=../temp
systemDir=../system
EOF
    chown teamcity:teamcity "$AGENT_HOME/conf/buildAgent.properties"
}

finalize() {
    log "finalize (run immediately before stop + capture)"
    systemctl stop teamcityagent.service 2>/dev/null || true
    $APT clean
    rm -rf "$AGENT_HOME"/logs/* "$AGENT_HOME"/work "$AGENT_HOME"/temp "$AGENT_HOME"/system \
           "$AGENT_HOME"/backup "$AGENT_HOME"/update /home/teamcity/.dotnet /home/teamcity/.nuget \
           /home/teamcity/.cache /home/teamcity/.local/share/NuGet /root/.dotnet /root/.nuget /root/.cache \
           /root/.local/share/powershell /home/teamcity/.local/share/powershell \
           /home/teamcity/.bash_history /root/.bash_history /home/ubuntu/.bash_history \
           /tmp/* /var/tmp/* /var/lib/apt/lists/*
    docker system prune --all --force --volumes >/dev/null 2>&1 || true
    journalctl --rotate >/dev/null 2>&1; journalctl --vacuum-time=1s >/dev/null 2>&1
    find /var/log -type f \( -name '*.gz' -o -name '*.[0-9]' \) -delete
    find /var/log -type f -exec truncate -s 0 {} +
    # New identity on every launch: machine-id, SSH host keys, hostname, instance data
    rm -f /etc/ssh/ssh_host_*
    cloud-init clean --logs --machine-id
    # Undo anything an accidental agent start wrote, then arm the agent for the image.
    write_agent_properties
    systemctl enable teamcityagent.service
    sync
    echo "finalize: agent enabled; stop the instance now (do not reboot it) and create the image"
}

verify() {
    local fail=0
    check() { if eval "$2" >/dev/null 2>&1; then echo "PASS  $1"; else echo "FAIL  $1"; fail=$((fail+1)); fi; }
    echo "=== verification"
    check "unattended-upgrades not installed"     "! dpkg -s unattended-upgrades"
    check "apt-daily-upgrade.timer masked"        "[ \"\$(systemctl is-enabled apt-daily-upgrade.timer)\" = masked ]"
    check "apt-daily.timer masked"                "[ \"\$(systemctl is-enabled apt-daily.timer)\" = masked ]"
    check "no pending upgrades"                   "[ -z \"\$(apt list --upgradable 2>/dev/null | grep -v -e Listing -e openjdk-21)\" ]"
    check "openjdk-21 held"                       "apt-mark showhold | grep -q openjdk-21-jre-headless"
    check "needrestart list-only"                 "grep -q \"'l'\" /etc/needrestart/conf.d/90-pwiz-no-autorestart.conf"
    check "tcp_retries2 = 6 (live and persisted)" "[ \$(sysctl -n net.ipv4.tcp_retries2) = 6 ] && grep -q 'tcp_retries2 = 6' /etc/sysctl.d/90-pwiz-tcp-retries.conf"
    check "snap refresh held"                     "snap refresh --time | grep -q '^hold: forever'"
    check "java 21 default"                       "java -version 2>&1 | grep -q 'version \"21'"
    check "g++ is C++17-capable (>=9)"            "[ \$(g++ -dumpversion | cut -d. -f1) -ge 9 ]"
    check "g++-9 present"                         "command -v g++-9"
    check "cmake >= 3.20"                         "dpkg --compare-versions \$(cmake --version | awk 'NR==1{print \$3}') ge 3.20"
    check "cmake builds a C++17 shared lib"       "d=\$(mktemp -d) && printf 'cmake_minimum_required(VERSION 3.20)\nproject(t CXX)\nset(CMAKE_CXX_STANDARD 17)\nset(CMAKE_CXX_STANDARD_REQUIRED ON)\nadd_library(t SHARED t.cpp)\n' > \$d/CMakeLists.txt && printf '#include <optional>\n#include <string_view>\nstd::optional<int> f(std::string_view s){return (int)s.size();}\n' > \$d/t.cpp && cmake -S \$d -B \$d/b && cmake --build \$d/b && rm -rf \$d"
    check "make"                                  "command -v make"
    check "docker running"                        "docker info"
    check "teamcity in docker group"              "id -nG teamcity | grep -qw docker"
    check "pigz"                                  "command -v pigz"
    check "git"                                   "git --version"
    check "dotnet SDK 8"                          "dotnet --list-sdks | grep -q '^8\\.'"
    check "dotnet SDK 10"                         "dotnet --list-sdks | grep -q '^10\\.'"
    check "pwsh $PWSH_SERIES"                     "pwsh -NoProfile -Command '\$PSVersionTable.PSVersion.ToString()' | grep -q '^$PWSH_SERIES\\.'"
    check "agent installed"                       "[ -x $AGENT_HOME/bin/agent.sh ] && ls $AGENT_HOME/BUILD_*"
    check "agent has no baked token"              "! grep -q authorizationToken $AGENT_HOME/conf/buildAgent.properties"
    check "agent has no baked name"               "grep -qx 'name=' $AGENT_HOME/conf/buildAgent.properties"
    check "agent not running on build box"        "! systemctl is-active teamcityagent.service"
    check "agent unit installed"                  "systemctl cat teamcityagent.service"
    check "agent service waits for network"       "systemctl cat teamcityagent.service | grep -q network-online.target"
    echo "=== versions"
    lsb_release -ds; uname -r; java -version 2>&1 | head -1; g++ --version | head -1; cmake --version | head -1
    docker --version; git --version; dotnet --list-sdks; pwsh --version 2>/dev/null; ls $AGENT_HOME/BUILD_* 2>/dev/null
    echo "=== $fail failure(s)"
    return $fail
}

case "${1:-}" in
    --finalize) finalize ;;
    --verify)   verify; exit $? ;;
    *)          provision; verify; exit $? ;;
esac
