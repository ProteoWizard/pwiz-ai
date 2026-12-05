# Opt a running process out of Windows' automatic QoS choice (explicit HighQoS), so a job launched with a hidden
# window is not confined to the efficiency cores of a hybrid CPU. Prints the throttling state before the change.
#   pwsh -File Set-HighQos.ps1 -ProcessId 18244,3192
param([Parameter(Mandatory)] [int[]]$ProcessId)
Add-Type -Namespace W -Name Q -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct PTS { public uint Version; public uint ControlMask; public uint StateMask; }
[DllImport("kernel32.dll", SetLastError=true)] public static extern IntPtr OpenProcess(uint a, bool i, int pid);
[DllImport("kernel32.dll", SetLastError=true)] public static extern bool GetProcessInformation(IntPtr h, int cls, ref PTS s, int size);
[DllImport("kernel32.dll", SetLastError=true)] public static extern bool SetProcessInformation(IntPtr h, int cls, ref PTS s, int size);
[DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
'@
foreach ($id in $ProcessId) {
    $h = [W.Q]::OpenProcess(0x0200 -bor 0x1000, $false, $id)       # PROCESS_SET_INFORMATION | QUERY_LIMITED_INFORMATION
    if ($h -eq [IntPtr]::Zero) { "pid ${id}: cannot open"; continue }
    $s = New-Object W.Q+PTS; $s.Version = 1
    $ok = [W.Q]::GetProcessInformation($h, 4, [ref]$s, 12)         # 4 = ProcessPowerThrottling
    "pid $id before: ok=$ok control=0x$('{0:X}' -f $s.ControlMask) state=0x$('{0:X}' -f $s.StateMask)"
    $s.Version = 1; $s.ControlMask = 1; $s.StateMask = 0           # EXECUTION_SPEED throttling explicitly off
    $ok = [W.Q]::SetProcessInformation($h, 4, [ref]$s, 12)
    "pid $id set HighQoS: ok=$ok"
    [void][W.Q]::CloseHandle($h)
}
