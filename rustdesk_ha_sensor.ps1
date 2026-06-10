# ============================================================================
#  RustDesk HA Sensor — Home Assistant Presence Monitor
# ============================================================================
# Detects active RustDesk remote sessions by analyzing TCP connections
# owned by rustdesk.exe. Reports state to Home Assistant as a binary_sensor.
# ============================================================================
# CONFIGURATION — Replace the placeholders below with your actual values
# ============================================================================

$haUrl            = "http://YOUR_HA_IP:8123"          # Your Home Assistant instance URL
$haToken          = "YOUR_HA_LONG_LIVED_TOKEN"         # Create at: Profile > Long-Lived Access Tokens
$entityId         = "binary_sensor.desktop_rustdesk_session"  # The binary_sensor entity in HA
$checkInterval    = 10    # seconds between checks
$connectedTimeout = 1     # seconds to stay "on" after last detection (debounce)
$heartbeatInterval = 60   # seconds between forced re-registrations (handles HA reboots)

# ============================================================================

function Test-RustDeskIncomingSession {
    try {
        $dproc = Get-CimInstance Win32_Process -Filter "Name like '%rustdesk%'" -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -like '*--server*' } | Select-Object -First 1
        if (-not $dproc) { return $false }
        $dpid = $dproc.ProcessId
        $dall = Get-NetTCPConnection -ErrorAction SilentlyContinue |
            Where-Object { $_.OwningProcess -eq $dpid }
        if (-not $dall) { return $false }
        $dlisten = @{}
        $dall | Where-Object { $_.State -eq "Listen" } | ForEach-Object {
            $dlisten["$($_.LocalAddress):$($_.LocalPort)"] = $true
        }
        $destab = $dall | Where-Object { $_.State -eq "Established" }
        foreach ($dc in $destab) {
            if ($dlisten.ContainsKey("$($dc.LocalAddress):$($dc.LocalPort)")) {
                return $true
            }
        }
        return $false
    } catch {
        return $false
    }
}

function Update-HomeAssistantState {
    param($state)
    $headers = @{
        "Authorization" = "Bearer $haToken"
        "Content-Type"  = "application/json"
    }
    $body = @{
        state      = $state
        attributes = @{
            friendly_name = "Desktop RustDesk Session"
            device_class  = "connectivity"
            icon          = "mdi:remote-desktop"
        }
    } | ConvertTo-Json

    try {
        Invoke-RestMethod -Uri "$haUrl/api/states/$entityId" -Method Post -Headers $headers -Body $body | Out-Null
        return $true
    } catch {
        Write-Host "[$(Get-Date -Format 'HH:mm:ss')] Failed to update HA: $_"
        return $false
    }
}

# ============================================================================

Write-Host "========================================"
Write-Host " RustDesk Session Monitor v2"
Write-Host " (HA reboot resilient)"
Write-Host "========================================"
Write-Host " HA URL    : $haUrl"
Write-Host " Entity    : $entityId"
Write-Host " Interval  : $checkInterval s  |  Debounce: $connectedTimeout s"
Write-Host " Heartbeat : $heartbeatInterval s (re-registers after HA reboots)"
Write-Host "========================================"
Write-Host ""

# Startup connectivity test
Write-Host "Testing Home Assistant connection..."
try {
    $ping = Invoke-RestMethod -Uri "$haUrl/api/" -Method Get `
        -Headers @{ "Authorization" = "Bearer $haToken" } -ErrorAction Stop
    Write-Host "[OK] Connected to HA (version: $($ping.version))"
} catch {
    Write-Host "[FAIL] Cannot reach HA: $_"
}

# Force-register entity immediately so it appears in HA
if (Update-HomeAssistantState "off") {
    Write-Host "[OK] Entity registered in HA."
}
Write-Host ""

$lastState        = ""
$lastDetectedTime = [datetime]::MinValue
$lastHeartbeat    = [datetime]::Now  # Start the heartbeat timer

try {
    while ($true) {
        $sessionActive = Test-RustDeskIncomingSession

        # If session is active, report immediately and press monitor wake button
        if ($sessionActive) {
            $lastDetectedTime = [datetime]::Now
            Update-HomeAssistantState "on" | Out-Null
            $lastState = "on"
            Start-Sleep -Milliseconds 500
        }
        if ($sessionActive) {
            try {
                $mh=@{"Authorization"="Bearer $haToken";"Content-Type"="application/json"}
                Invoke-RestMethod -Uri "$haUrl/api/services/button/press" -Method Post -Headers $mh -Body (@{entity_id="button.desktop_monitorwake"}|ConvertTo-Json) -ErrorAction Stop | Out-Null
            } catch {}
        }

        $elapsed      = ([datetime]::Now - $lastDetectedTime).TotalSeconds
        $currentState = if ($sessionActive -or $elapsed -lt $connectedTimeout) { "on" } else { "off" }

        $timeSinceHeartbeat = ([datetime]::Now - $lastHeartbeat).TotalSeconds
        $heartbeatDue       = $timeSinceHeartbeat -ge $heartbeatInterval

        # Push to HA if:
        #   (a) state changed, OR
        #   (b) heartbeat interval elapsed (re-registers entity after HA reboots)
        if ($currentState -ne $lastState -or $heartbeatDue) {
            if (Update-HomeAssistantState $currentState) {
                $reason = if ($currentState -ne $lastState) { "state-change" } else { "heartbeat" }
                Write-Host "[$(Get-Date -Format 'HH:mm:ss')] State -> $currentState ($reason)"
                if ($currentState -eq "off" -and $lastState -eq "on") {
                    try {
                        $mh=@{"Authorization"="Bearer $haToken";"Content-Type"="application/json"}
                        Invoke-RestMethod -Uri "$haUrl/api/services/button/press" -Method Post -Headers $mh -Body (@{entity_id="button.desktop_monitorsleep"}|ConvertTo-Json) -ErrorAction Stop | Out-Null
                    } catch {}
                }
                $lastState     = $currentState
                $lastHeartbeat = [datetime]::Now
            }
        }

        Start-Sleep -Seconds $checkInterval
    }
} catch {} finally {
    Update-HomeAssistantState "off" | Out-Null
    Write-Host "Monitor stopped."
}