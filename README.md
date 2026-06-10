# RustDesk HA Sensor 🖥️🔌

A Windows PowerShell-based presence sensor that monitors **RustDesk remote sessions** and reports connection state to **Home Assistant** via the REST API. Creates a `binary_sensor` entity that is `on` while a remote session is active and `off` when disconnected.

---

## Architecture

```
┌──────────────────────────────────────────────────────┐
│                  Windows PC                           │
│                                                       │
│  wscript.exe                                          │
│    └─ launcher.vbs (auto-restart wrapper)             │
│         └─ powershell.exe (hidden window)              │
│              └─ rustdesk_ha_sensor.ps1                 │
│                   ├─ Polls TCP connections             │
│                   ├─ Detects rustdesk.exe --server     │
│                   │  + established session sockets     │
│                   └─ POSTs state to HA REST API        │
│                                                       │
└──────────────────────┬────────────────────────────────┘
                       │ HTTP POST
                       ▼
┌──────────────────────────────────────────────────────┐
│            Home Assistant Instance                     │
│                                                       │
│  Entity: binary_sensor.desktop_rustdesk_session        │
│  States: on / off                                      │
│  Device class: connectivity                            │
└──────────────────────────────────────────────────────┘
```

### How RustDesk Session Detection Works

1. **Find the RustDesk process**: Uses `Get-CimInstance` to locate `rustdesk.exe` running with `--server` flag (the incoming-session listener)
2. **Collect its TCP sockets**: Queries `Get-NetTCPConnection` for all connections owned by that process
3. **Identify listening ports**: Builds a map of `LocalAddress:LocalPort` entries in LISTEN state
4. **Match established connections**: Any ESTABLISHED connection whose local endpoint matches a known listener = active remote session
5. **Debounce**: A `$connectedTimeout` keeps the sensor `on` briefly after disconnection to prevent flickering
6. **Heartbeat**: Re-registers the entity every `$heartbeatInterval` seconds so it survives HA restarts

---

## Files

| File | Purpose |
|------|---------|
| `rustdesk_ha_sensor.ps1` | **Main sensor** — detects RustDesk sessions and reports to HA |
| `launcher.vbs` | **Silent launcher** — runs PowerShell with no window, auto-restarts on crash |
| `rustdesk_ha_sensor.vbs` | **Alternative launcher** (simpler, no `.ps1` path dependency) |
| `setup.bat` | **Admin setup** — creates a scheduled task for boot-time auto-start |
| `rustdesk_debug.ps1` | **Debug tool** — dumps all RustDesk process/connection info for troubleshooting |

---

## Prerequisites

- Windows 10/11 with PowerShell 5.1+
- RustDesk installed (any version)
- Home Assistant instance accessible from the Windows PC
- [Long-Lived Access Token](https://www.home-assistant.io/docs/authentication/#your-account-profile) from HA

---

## Setup

### 1. Configure

Open `rustdesk_ha_sensor.ps1` and replace the placeholders at the top:

```powershell
$haUrl   = "http://YOUR_HA_IP:8123"    # Your Home Assistant URL
$haToken = "YOUR_HA_LONG_LIVED_TOKEN"  # From HA Profile > Long-Lived Access Tokens
```

The entity ID defaults to `binary_sensor.desktop_rustdesk_session`. You can change it if desired.

### 2. Manual Test

Run the following directly in a PowerShell window:

```powershell
powershell.exe -ExecutionPolicy Bypass -File "path\to\rustdesk_ha_sensor.ps1"
```

While connected via RustDesk from another machine, verify the sensor reports `on`.

### 3. Install as a Service (Autostart)

**Run `setup.bat` as Administrator.** This will:

1. Validate all files exist in the same folder
2. Create a Windows Scheduled Task named `RustDesk_HA_Sensor`
3. Configure it to launch `launcher.vbs` at system boot (1 min delay)
4. Auto-restart on failure (up to 9999 times, every 1 minute)
5. Start the sensor immediately

### 4. In Home Assistant

The sensor will appear as `binary_sensor.desktop_rustdesk_session` after the first API call. You can use it in automations, dashboards, or Lovelace cards:

```yaml
type: entity
entity: binary_sensor.desktop_rustdesk_session
icon: mdi:remote-desktop
```

---

## Advanced Configuration

The following parameters are tunable in `rustdesk_ha_sensor.ps1`:

| Parameter | Default | Description |
|-----------|---------|-------------|
| `$checkInterval` | 10s | How often to poll for RustDesk connections |
| `$connectedTimeout` | 1s | Debounce — keeps sensor `on` after session ends |
| `$heartbeatInterval` | 60s | Re-registers entity in HA (survives HA reboots) |

### Monitor Wake/Sleep Integration

The sensor automatically triggers HA button entities when sessions start/end:
- **Session starts**: Presses `button.desktop_monitorwake` to wake the display
- **Session ends**: Presses `button.desktop_monitorsleep` to put the display to sleep

Create these `button` entities in your HA configuration if you want this behavior, or comment out the relevant lines.

---

## Management Commands

```batch
:: Start sensor
schtasks /run /tn "RustDesk_HA_Sensor"

:: Stop sensor
schtasks /end /tn "RustDesk_HA_Sensor"

:: Remove completely
schtasks /delete /tn "RustDesk_HA_Sensor" /f
```

---

## Troubleshooting

### Sensor always shows `off` during an active session

Run `rustdesk_debug.ps1` on the Windows PC while connected via RustDesk from another machine. This dumps all process info, TCP connections, listening ports, and UDP sockets — share the output for diagnosis.

Common issues:
- RustDesk is running but not in `--server` mode (check services)
- Firewall blocking `Get-NetTCPConnection` cmdlet
- RustDesk connection uses UDP only (check `rustdesk_debug.ps1` output)
- Running the script before establishing the session (the sensor only detects *incoming* connections against listening sockets)

### HA connection fails

Verify:
- HA URL is reachable from the Windows PC (`curl http://YOUR_HA_IP:8123/api/`)
- Long-Lived Access Token is valid and not expired
- No firewall rules blocking outbound HTTP from PowerShell

---

## License

MIT