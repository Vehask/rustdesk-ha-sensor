' ============================================================
'  RustDesk HA Sensor Launcher v2 - Auto-Restart on Crash
'  Wraps PowerShell in a loop so it restarts if it dies.
'  Uses relative path resolution (keep in same folder as .ps1).
' ============================================================

Dim shell, scriptDir, psScript
Set shell = CreateObject("Wscript.Shell")
scriptDir = Left(WScript.ScriptFullName, InStrRev(WScript.ScriptFullName, "\"))
psScript  = scriptDir & "rustdesk_ha_sensor.ps1"

Dim RetryDelay
RetryDelay = 10  ' seconds to wait between restarts

Do While True
    shell.Run "powershell.exe -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & psScript & """", 0, True
    WScript.Sleep RetryDelay * 1000
Loop