' ============================================================
'  RustDesk HA Sensor - Silent Launcher
'  Runs the PowerShell sensor with no visible window.
'  Loops forever — restarts the script if it ever exits.
' ============================================================
Dim shell, scriptDir, psScript

Set shell = CreateObject("WScript.Shell")
scriptDir = Left(WScript.ScriptFullName, InStrRev(WScript.ScriptFullName, "\"))
psScript  = scriptDir & "rustdesk_ha_sensor.ps1"

Do
    ' WindowStyle 0 = completely hidden, no window at all
    shell.Run "powershell.exe -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & psScript & """", 0, True
    ' True = wait for it to finish before restarting
    ' If we reach here the script exited — wait 10s then restart
    WScript.Sleep 10000
Loop