@echo off
:: ============================================================
::  RustDesk HA Sensor - Setup  (run once as Administrator)
:: ============================================================
setlocal EnableDelayedExpansion

echo ============================================================
echo  RustDesk HA Sensor - Setup
echo ============================================================
echo.

net session >nul 2>&1
if %errorLevel% neq 0 (
    echo [ERROR] Run this script as Administrator.
    pause & exit /b 1
)

set "SCRIPT_DIR=%~dp0"
set "LAUNCHER=%SCRIPT_DIR%launcher.vbs"
set "PS_SCRIPT=%SCRIPT_DIR%rustdesk_ha_sensor.ps1"

if not exist "%PS_SCRIPT%" (
    echo [ERROR] rustdesk_ha_sensor.ps1 not found in %SCRIPT_DIR%
    pause & exit /b 1
)
if not exist "%LAUNCHER%" (
    echo [ERROR] launcher.vbs not found in %SCRIPT_DIR%
    pause & exit /b 1
)

:: Remove any previous versions of this task
schtasks /delete /tn "RustDesk_HA_Sensor" /f >nul 2>&1
schtasks /delete /tn "RustDesk_MQTT_Sensor" /f >nul 2>&1

set "TASK_USER=%USERDOMAIN%\%USERNAME%"
set "XML_FILE=%TEMP%\rustdesk_task.xml"

(
echo ^<?xml version="1.0" encoding="UTF-16"?^>
echo ^<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task"^>
echo   ^<RegistrationInfo^>
echo     ^<Description^>RustDesk HA presence sensor^</Description^>
echo   ^</RegistrationInfo^>
echo   ^<Triggers^>
echo     ^<BootTrigger^>
echo       ^<Enabled^>true^</Enabled^>
echo       ^<Delay^>PT1M^</Delay^>
echo     ^</BootTrigger^>
echo   ^</Triggers^>
echo   ^<Principals^>
echo     ^<Principal id="Author"^>
echo       ^<UserId^>%TASK_USER%^</UserId^>
echo       ^<LogonType^>InteractiveToken^</LogonType^>
echo       ^<RunLevel^>HighestAvailable^</RunLevel^>
echo     ^</Principal^>
echo   ^</Principals^>
echo   ^<Settings^>
echo     ^<MultipleInstancesPolicy^>IgnoreNew^</MultipleInstancesPolicy^>
echo     ^<DisallowStartIfOnBatteries^>false^</DisallowStartIfOnBatteries^>
echo     ^<StopIfGoingOnBatteries^>false^</StopIfGoingOnBatteries^>
echo     ^<AllowHardTerminate^>true^</AllowHardTerminate^>
echo     ^<StartWhenAvailable^>true^</StartWhenAvailable^>
echo     ^<ExecutionTimeLimit^>PT0S^</ExecutionTimeLimit^>
echo     ^<RestartOnFailure^>
echo       ^<Interval^>PT1M^</Interval^>
echo       ^<Count^>9999^</Count^>
echo     ^</RestartOnFailure^>
echo     ^<IdleSettings^>
echo       ^<StopOnIdleEnd^>false^</StopOnIdleEnd^>
echo       ^<RestartOnIdle^>false^</RestartOnIdle^>
echo     ^</IdleSettings^>
echo   ^</Settings^>
echo   ^<Actions^>
echo     ^<Exec^>
echo       ^<Command^>wscript.exe^</Command^>
echo       ^<Arguments^>"%LAUNCHER%"^</Arguments^>
echo     ^</Exec^>
echo   ^</Actions^>
echo ^</Task^>
) > "%XML_FILE%"

schtasks /create /tn "RustDesk_HA_Sensor" /xml "%XML_FILE%" /f
set "TASK_ERR=%errorLevel%"
del "%XML_FILE%" >nul 2>&1

if %TASK_ERR% neq 0 (
    echo [ERROR] Failed to create Scheduled Task.
    pause & exit /b 1
)

echo [OK] Scheduled Task created.
echo      Trigger  : System boot (1 minute delay)
echo      Launcher : launcher.vbs (completely silent, no window)
echo      Restarts : Every 1 min on failure, up to 9999 times
echo.
echo Starting sensor now...
schtasks /run /tn "RustDesk_HA_Sensor" >nul
echo [OK] Sensor started silently.
echo.
echo ============================================================
echo  Setup complete! You will not see any window from now on.
echo.
echo  Keep all files in the same folder:
echo    rustdesk_ha_sensor.ps1
echo    launcher.vbs
echo    setup.bat
echo.
echo  To stop:   schtasks /end /tn "RustDesk_HA_Sensor"
echo  To start:  schtasks /run /tn "RustDesk_HA_Sensor"
echo  To remove: schtasks /delete /tn "RustDesk_HA_Sensor" /f
echo ============================================================
pause