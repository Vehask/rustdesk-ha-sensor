# ============================================================================
# RustDesk Connection Debugger
# Run this ON THE HOME PC while actively connected via RustDesk from another
# machine. It will dump everything useful to help identify the right detection
# method.
# ============================================================================

Write-Host "========================================"
Write-Host " RustDesk Connection Debugger"
Write-Host "========================================"
Write-Host ""

# 1. All RustDesk processes
Write-Host "--- RustDesk Processes ---"
$rdProcs = Get-Process -Name "rustdesk" -ErrorAction SilentlyContinue
if ($rdProcs) {
    $rdProcs | Format-Table Id, ProcessName, MainWindowTitle, CPU, WorkingSet -AutoSize
} else {
    Write-Host "(no rustdesk.exe processes found)"
}

# 2. ALL TCP connections owned by rustdesk.exe
Write-Host ""
Write-Host "--- TCP Connections owned by rustdesk.exe (all states) ---"
$rdPids = $rdProcs | Select-Object -ExpandProperty Id

$allConns = Get-NetTCPConnection -ErrorAction SilentlyContinue
$rdConns  = $allConns | Where-Object { $rdPids -contains $_.OwningProcess }

if ($rdConns) {
    $rdConns | Sort-Object State, LocalPort |
        Select-Object LocalAddress, LocalPort, RemoteAddress, RemotePort, State,
            @{N="PID"; E={$_.OwningProcess}} |
        Format-Table -AutoSize
} else {
    Write-Host "(no TCP connections found for rustdesk.exe)"
    Write-Host ""
    Write-Host "NOTE: This may mean Get-NetTCPConnection cannot see RustDesk's"
    Write-Host "      connections. Trying a netstat fallback..."
    Write-Host ""
    Write-Host "--- netstat fallback (rustdesk PIDs: $($rdPids -join ', ')) ---"
    foreach ($pid in $rdPids) {
        netstat -ano | Select-String "\s+$pid$"
    }
}

# 3. All ESTABLISHED connections on common RustDesk ports
Write-Host ""
Write-Host "--- ESTABLISHED connections on ports 21115-21119 ---"
$rdPorts = @(21115, 21116, 21117, 21118, 21119)
$portConns = $allConns | Where-Object {
    $_.State -eq "Established" -and
    ($rdPorts -contains $_.LocalPort -or $rdPorts -contains $_.RemotePort)
}
if ($portConns) {
    $portConns | Select-Object LocalAddress, LocalPort, RemoteAddress, RemotePort, State,
        @{N="PID"; E={$_.OwningProcess}} | Format-Table -AutoSize
} else {
    Write-Host "(none on standard RustDesk ports)"
}

# 4. All ESTABLISHED connections for rustdesk PIDs
Write-Host ""
Write-Host "--- All ESTABLISHED connections owned by rustdesk.exe ---"
$established = $rdConns | Where-Object { $_.State -eq "Established" }
if ($established) {
    $established | Select-Object LocalAddress, LocalPort, RemoteAddress, RemotePort,
        @{N="PID"; E={$_.OwningProcess}} | Format-Table -AutoSize
} else {
    Write-Host "(none - this is the core problem if you are currently connected!)"
}

# 5. Listening ports owned by rustdesk.exe
Write-Host ""
Write-Host "--- LISTENING ports owned by rustdesk.exe ---"
$listening = $rdConns | Where-Object { $_.State -eq "Listen" }
if ($listening) {
    $listening | Select-Object LocalAddress, LocalPort, @{N="PID"; E={$_.OwningProcess}} |
        Format-Table -AutoSize
} else {
    Write-Host "(none)"
}

# 6. UDP sockets for rustdesk (RustDesk uses UDP too)
Write-Host ""
Write-Host "--- UDP sockets owned by rustdesk.exe ---"
$udpConns = Get-NetUDPEndpoint -ErrorAction SilentlyContinue |
    Where-Object { $rdPids -contains $_.OwningProcess }
if ($udpConns) {
    $udpConns | Select-Object LocalAddress, LocalPort, @{N="PID"; E={$_.OwningProcess}} |
        Format-Table -AutoSize
} else {
    Write-Host "(none, or access denied)"
}

# 7. Raw netstat for full picture
Write-Host ""
Write-Host "--- Full netstat for rustdesk PIDs ---"
foreach ($pid in $rdPids) {
    Write-Host "(PID $pid)"
    netstat -ano | Select-String "\s+$pid$" | ForEach-Object { Write-Host "  $_" }
}

Write-Host ""
Write-Host "========================================"
Write-Host " Done. Share the output above to identify"
Write-Host " the correct detection method."
Write-Host "========================================"
Write-Host ""
Write-Host "Press any key to exit..."
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")