@echo off
set "AMD_SELF=%~f0"
setlocal EnableDelayedExpansion

openfiles >nul 2>&1
if %errorlevel% NEQ 0 (
    echo Requesting Administrator privileges...
    powershell -NoProfile -Command "Start-Process -FilePath $env:AMD_SELF -Verb RunAs"
    exit /b
)

::Made by imribiy
::Last updated 12/10/2026
::https://github.com/imribiy/amd-gpu-tweaks
::
::Same values and behaviour as the XOS Toolkit's "AMD Radeon GPU Tweaks" (Gaming page):
::  Safe          driver telemetry and Chill/Boost off, ASPM and spread spectrum off,
::                ULPS left to the driver, every Experimental value back to the driver's default.
::  Experimental  Safe plus forced high clocks and clock/power gating off (more heat and power).
::  Revert        every value back to the installed driver's own default, read from its INF.
::All three apply to every AMD GPU key, disable or restore the AMD crash/log services and set or
::remove the global MPO switch.

set "base=HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}"
set "svcroot=HKLM\SYSTEM\CurrentControlSet\Services"
::Shared with the XOS Toolkit, so either one can revert what the other applied.
set "svcbackup=HKLM\SOFTWARE\XOSToolkit\AmdServiceBackup"

::Values Safe sets (Revert puts them back to the driver's default).
set "safe_values=ReportAnalytics NotifySubscription AllowSubscription ShowReleaseNotes KMD_EnableAmdFendrOptions KMD_ChillEnabled KMD_RadeonBoostEnabled EnableAspmL0s EnableAspmL1 EnableAspmL1SS DisableAspmL0s DisableAspmL1 EnableSpreadSpectrum EnableVcePllSpreadSpectrum"
::Values only Experimental sets. Safe puts them back to the driver's default, because the driver
::ships some of them (StutterMode, PP_SclkDeepSleepDisable, EnableVceSwClockGating, ...).
set "experimental_values=StutterMode KMD_DeLagEnabled KMD_FramePacingSupport DalDisableStutter DisableBlockWrite DisableFBCSupport DisableFBCForFullScreenApp PP_Force3DPerformanceMode PP_ForceHighDPMLevel PP_SclkDeepSleepDisable PP_GfxOffControl PP_ThermalAutoThrottlingEnable PP_EnableRaceToIdle DisableGfxClockGating DisableVceClockGating DisableSamuClockGating DisableRomMGCGClockGating DisableGfxCoarseGrainClockGating DisableGfxMediumGrainClockGating DisableGfxFineGrainClockGating DisableHdpMGClockGating DisableXdmaSclkGating DisableRomMediumGrainClockGating DisableNbioMediumGrainClockGating DisableMcMediumGrainClockGating IRQMgrDisableIHClockGating EnableVceSwClockGating EnableUvdClockGating EnableGfxClockGatingThruSmu EnableSysClockGatingThruSmu DalFineGrainClockGating DisableGfxMGLS DisableHdpClockPowerGating DisableUVDPowerGating DisableVCEPowerGating DisableAcpPowerGating DisableDrmdmaPowerGating DisableGfxCGPowerGating DisableStaticGfxMGPowerGating DisableDynamicGfxMGPowerGating DisableCpPowerGating DisableGDSPowerGating DisableXdmaPowerGating DisableGFXPipelinePowerGating DisableQuickGfxMGPowerGating DisablePowerGating SMU_DisableMmhubPowerGating SMU_DisableAthubPowerGating DalForceMaxDisplayClock DalDisableClockGating DalDisableDeepSleep DalDisableDiv2"
::ULPS and D3cold values older versions of this script set. Safe and Experimental delete them;
::Revert restores the driver's own values only when its INF can be read.
set "removed_values=EnableUlps EnableUlps_NA PP_DisableULPS KMD_EnableULPS KMD_ForceD3ColdSupport"

echo.
echo       AMD RADEON TWEAKS
echo.
echo   [1] Apply Safe
echo   [2] Apply Experimental
echo   [3] Revert
echo.

choice /c 123 /n /m "Select option: "
set "mode=%errorlevel%"

set "keys="
set "count=0"
for /f "tokens=*" %%A in ('reg query "%base%" /k /f "*" 2^>nul ^| findstr /r "\\[0-9][0-9][0-9][0-9]$"') do (
    reg query "%%A" /v "ProviderName" 2>nul | "%SystemRoot%\System32\find.exe" /i "Advanced Micro Devices" >nul
    if !errorlevel! equ 0 (
        set "keys=!keys! "%%A""
        set /a count+=1
        echo [OK] Found AMD GPU at: %%A
    )
)

if %count% equ 0 (
    echo [ERROR] Could not find any AMD GPUs.
    echo Aborting to prevent damage to non-AMD devices.
    echo If you have AMD GPU but this script failed, try to reinstall your GPU drivers.
    pause
    exit /b
)

if "%mode%"=="3" goto :revert

:: Back up the AMD service start types once, before the first disable. No backup, no changes.
set "backupfail=0"
for %%S in ("AMD Crash Defender Service" "amdfendr" "amdfendrmgr" "amdlog") do (
    reg query "%svcroot%\%%~S" >nul 2>&1 && (
        set "start="
        for /f "tokens=3" %%V in ('reg query "%svcroot%\%%~S" /v "Start" 2^>nul ^| "%SystemRoot%\System32\find.exe" /i "Start"') do set /a start=%%V
        reg query "%svcbackup%" /v "%%~S" >nul 2>&1 || (
            if not defined start (
                set "backupfail=1"
            ) else if not "!start!"=="4" (
                reg add "%svcbackup%" /v "%%~S" /t REG_DWORD /d !start! /f >nul 2>&1 || set "backupfail=1"
            )
        )
    )
)
if "%backupfail%"=="1" (
    echo [ERROR] The current AMD service configuration could not be backed up. No changes were made.
    pause
    exit /b
)

for %%K in (%keys%) do (
    set "target=%%~K"
    call :safe
    if "%mode%"=="2" (call :experimental) else (call :stock "%%~K" "%experimental_values%" "")
)

set "failed=0"
for %%S in ("AMD Crash Defender Service" "amdfendr" "amdfendrmgr" "amdlog") do (
    reg query "%svcroot%\%%~S" >nul 2>&1 && (
        reg add "%svcroot%\%%~S" /v "Start" /t REG_DWORD /d 4 /f >nul 2>&1 || (
            echo [WARN] Could not disable the %%~S service.
            set "failed=1"
        )
    )
)

:: MPO off (global DWM key)
reg add "HKLM\SOFTWARE\Microsoft\Windows\Dwm" /v "OverlayTestMode" /t REG_DWORD /d 5 /f >nul

if "%mode%"=="2" (set "done=Experimental tweaks applied") else (set "done=Safe tweaks applied")
echo.
echo =========================================================
if "%failed%"=="1" (echo DONE WITH WARNINGS: %done%, but see the warnings above.) else (echo SUCCESS: %done%.)
echo You must RESTART your PC for changes to take effect.
echo =========================================================
pause
exit /b

:safe
reg add "%target%" /v "ReportAnalytics" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "NotifySubscription" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "AllowSubscription" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "ShowReleaseNotes" /t REG_DWORD /d 0 /f >nul

reg add "%target%" /v "KMD_EnableAmdFendrOptions" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "KMD_ChillEnabled" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "KMD_RadeonBoostEnabled" /t REG_DWORD /d 0 /f >nul

:: ULPS and D3cold are left to the driver: older versions of this script set these.
for %%V in (%removed_values%) do reg delete "%target%" /v "%%V" /f >nul 2>&1

reg add "%target%" /v "EnableAspmL0s" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "EnableAspmL1" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "EnableAspmL1SS" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "DisableAspmL0s" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableAspmL1" /t REG_DWORD /d 1 /f >nul

reg add "%target%" /v "EnableSpreadSpectrum" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "EnableVcePllSpreadSpectrum" /t REG_DWORD /d 0 /f >nul
exit /b

:experimental
reg add "%target%" /v "PP_Force3DPerformanceMode" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "PP_ForceHighDPMLevel" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "PP_SclkDeepSleepDisable" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "PP_GfxOffControl" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "PP_ThermalAutoThrottlingEnable" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "PP_EnableRaceToIdle" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "StutterMode" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "KMD_DeLagEnabled" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "KMD_FramePacingSupport" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "DalDisableStutter" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableBlockWrite" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableFBCSupport" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableFBCForFullScreenApp" /t REG_DWORD /d 1 /f >nul

reg add "%target%" /v "DisableGfxClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableVceClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableSamuClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableRomMGCGClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableGfxCoarseGrainClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableGfxMediumGrainClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableGfxFineGrainClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableHdpMGClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableXdmaSclkGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableRomMediumGrainClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableNbioMediumGrainClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableMcMediumGrainClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "IRQMgrDisableIHClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "EnableVceSwClockGating" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "EnableUvdClockGating" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "EnableGfxClockGatingThruSmu" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "EnableSysClockGatingThruSmu" /t REG_DWORD /d 0 /f >nul
reg add "%target%" /v "DalFineGrainClockGating" /t REG_DWORD /d 0 /f >nul

reg add "%target%" /v "DisableGfxMGLS" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableHdpClockPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableUVDPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableVCEPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableAcpPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableDrmdmaPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableGfxCGPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableStaticGfxMGPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableDynamicGfxMGPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableCpPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableGDSPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableXdmaPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableGFXPipelinePowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisableQuickGfxMGPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DisablePowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "SMU_DisableMmhubPowerGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "SMU_DisableAthubPowerGating" /t REG_DWORD /d 1 /f >nul

reg add "%target%" /v "DalForceMaxDisplayClock" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DalDisableClockGating" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DalDisableDeepSleep" /t REG_DWORD /d 1 /f >nul
reg add "%target%" /v "DalDisableDiv2" /t REG_DWORD /d 1 /f >nul
exit /b

:revert
for %%K in (%keys%) do call :stock "%%~K" "%safe_values% %experimental_values%" "%removed_values%"

set "failed=0"
for %%S in ("AMD Crash Defender Service:2" "amdfendr:3" "amdfendrmgr:3" "amdlog:3") do (
    for /f "tokens=1,2 delims=:" %%A in ("%%~S") do (
        set "start=%%B"
        for /f "tokens=*" %%L in ('reg query "%svcbackup%" /v "%%A" 2^>nul ^| "%SystemRoot%\System32\find.exe" /i "REG_DWORD"') do for %%T in (%%L) do set /a start=%%T
        reg query "%svcroot%\%%A" >nul 2>&1 && (
            reg add "%svcroot%\%%A" /v "Start" /t REG_DWORD /d !start! /f >nul 2>&1 || (
                echo [WARN] Could not restore the %%A service.
                set "failed=1"
            )
        )
    )
)
if "%failed%"=="0" reg delete "%svcbackup%" /f >nul 2>&1

:: MPO back to the Windows default
reg delete "HKLM\SOFTWARE\Microsoft\Windows\Dwm" /v "OverlayTestMode" /f >nul 2>&1

echo.
echo =========================================================
if "%failed%"=="1" (echo DONE WITH WARNINGS: tweaks reverted, but see the warnings above.) else (echo SUCCESS: All tweaks reverted.)
echo You must RESTART your PC for changes to take effect.
echo =========================================================
pause
exit /b

:: Puts the named values of one GPU key back to the installed driver's default, read from the
:: driver's INF (InfPath, InfSection and InfSectionExt of the key, its AddReg HKR values).
:: A value the INF does not set is deleted. %3 names values touched only when the INF can be read.
:: Without a readable INF the values in %2 are deleted. The reader is the PowerShell block at the
:: end of this file.
:stock
set "AMD_KEY=%~1"
set "AMD_NAMES=%~2"
set "AMD_NAMES_IF_INF=%~3"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$f=[IO.File]::ReadAllText($env:AMD_SELF); iex $f.Substring($f.LastIndexOf('<#AMD-INF-READER#>'))"
exit /b

<#AMD-INF-READER#>
$ErrorActionPreference = 'Stop'
$key = 'Registry::' + $env:AMD_KEY
$short = Split-Path $env:AMD_KEY -Leaf
$names = @($env:AMD_NAMES -split '\s+' | Where-Object { $_ })
$namesIfInf = @($env:AMD_NAMES_IF_INF -split '\s+' | Where-Object { $_ })

function Unquote([string]$t) {
    if ($t.Length -ge 2 -and $t.StartsWith('"') -and $t.EndsWith('"')) { return $t.Substring(1, $t.Length - 2) }
    return $t
}

function Parse-Number([string]$t) {
    $t = $t.Trim()
    if ($t -match '^0[xX]\s*([0-9a-fA-F]+)$') {
        $n = [uint64]0
        if ([uint64]::TryParse($Matches[1], [Globalization.NumberStyles]::AllowHexSpecifier, [Globalization.CultureInfo]::InvariantCulture, [ref]$n) -and $n -le [uint32]::MaxValue) { return [uint32]$n }
        return $null
    }
    if ($t -match '^\+?([0-9]+)$') { $n = [uint64]0; if ([uint64]::TryParse($Matches[1], [ref]$n) -and $n -le [uint32]::MaxValue) { return [uint32]$n } }
    return $null
}

function Strip-Comment([string]$line) {
    $quoted = $false
    for ($i = 0; $i -lt $line.Length; $i++) {
        if ($line[$i] -eq '"') { $quoted = -not $quoted }
        elseif ($line[$i] -eq ';' -and -not $quoted) { return $line.Substring(0, $i) }
    }
    return $line
}

function Read-Stock {
    $gpu = Get-Item -LiteralPath $key
    $infName = [string]$gpu.GetValue('InfPath')
    $section = [string]$gpu.GetValue('InfSection')
    $ext = [string]$gpu.GetValue('InfSectionExt')
    if (-not $infName.Trim() -or -not $section.Trim()) { throw 'the GPU key has no InfPath or InfSection' }
    $windows = if ($env:SystemRoot) { $env:SystemRoot } elseif ($env:windir) { $env:windir } else { 'C:\Windows' }
    $infFile = Join-Path (Join-Path $windows 'INF') $infName.Trim()
    if (-not (Test-Path -LiteralPath $infFile -PathType Leaf)) { throw "$infFile is not present" }
    $text = [IO.File]::ReadAllText($infFile)

    $sections = @{}
    $current = $null
    $pending = ''
    foreach ($raw in ($text -replace "`r`n", "`n" -replace "`r", "`n") -split "`n") {
        $line = $pending + (Strip-Comment $raw).Trim()
        $pending = ''
        if ($line.EndsWith('\')) { $pending = $line.Substring(0, $line.Length - 1); continue }
        if (-not $line) { continue }
        if ($line.StartsWith('[') -and $line.EndsWith(']')) {
            $current = $line.Substring(1, $line.Length - 2).Trim()
            if (-not $sections.ContainsKey($current)) { $sections[$current] = New-Object System.Collections.ArrayList }
            continue
        }
        if ($current) { [void]$sections[$current].Add($line) }
    }

    $strings = @{}
    if ($sections.ContainsKey('Strings')) {
        foreach ($line in $sections['Strings']) {
            $e = $line.IndexOf('=')
            if ($e -gt 0) { $strings[$line.Substring(0, $e).Trim()] = Unquote $line.Substring($e + 1).Trim() }
        }
    }

    $installName = $section.Trim() + $ext.Trim()
    $install = if ($sections.ContainsKey($installName)) { $sections[$installName] } elseif ($sections.ContainsKey($section.Trim())) { $sections[$section.Trim()] } else { $null }
    if ($null -eq $install) { throw "section [$installName] is not in $infName" }

    $addSections = @()
    foreach ($line in $install) {
        $e = $line.IndexOf('=')
        if ($e -le 0 -or $line.Substring(0, $e).Trim() -ne 'AddReg') { continue }
        $addSections += @($line.Substring($e + 1).Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    }

    $values = @{}
    foreach ($name in $addSections) {
        if (-not $sections.ContainsKey($name)) { continue }
        foreach ($line in $sections[$name]) {
            $fields = @()
            $field = ''
            $quoted = $false
            foreach ($c in $line.ToCharArray()) {
                if ($c -eq '"') { $quoted = -not $quoted; $field += $c }
                elseif ($c -eq ',' -and -not $quoted) { $fields += $field.Trim(); $field = '' }
                else { $field += $c }
            }
            $fields += $field.Trim()
            $fields = @($fields | ForEach-Object {
                if ($_.Length -gt 2 -and $_.StartsWith('%') -and $_.EndsWith('%') -and $strings.ContainsKey($_.Substring(1, $_.Length - 2))) { $strings[$_.Substring(1, $_.Length - 2)] }
                else { Unquote $_ }
            })
            if ($fields.Count -lt 3 -or $fields[0] -ne 'HKR' -or $fields[1] -or -not $fields[2]) { continue }
            $k = $fields[2]
            $flagText = if ($fields.Count -gt 3) { $fields[3] } else { '' }
            $flags = if ($flagText) { Parse-Number $flagText } else { [uint32]0 }
            if ($null -eq $flags) { $values[$k] = 'unsupported'; continue }
            if (([int64]$flags -band 4) -ne 0) { $values.Remove($k); continue }
            $kind = [int64]$flags -band [int64]4294901761
            $data = if ($fields.Count -gt 4) { $fields[4] } else { '' }
            if ($kind -eq 65537) {
                $n = Parse-Number $data
                $values[$k] = if ($null -eq $n) { 'unsupported' } else { @{ Dword = $n } }
            }
            elseif ($kind -eq 0) { $values[$k] = @{ Str = $data } }
            else { $values[$k] = 'unsupported' }
        }
    }
    if ($values.Count -eq 0) { throw "section [$installName] in $infName gives no software-key values" }
    Write-Host "[OK] Driver defaults for ${short}: $($values.Count) values from $($infName.Trim()) [$installName]"
    return $values
}

try { $stock = Read-Stock }
catch {
    $stock = $null
    Write-Host "[WARN] Driver defaults for ${short} could not be read: $($_.Exception.Message). The values are deleted instead."
}

$todo = if ($stock) { $names + $namesIfInf } else { $names }
$failed = 0
foreach ($n in $todo) {
    try {
        $v = if ($stock -and $stock.ContainsKey($n)) { $stock[$n] } else { $null }
        if ($v -eq 'unsupported') { continue }
        if ($null -eq $v) { Remove-ItemProperty -LiteralPath $key -Name $n -ErrorAction SilentlyContinue }
        elseif ($v.ContainsKey('Dword')) {
            $signed = [BitConverter]::ToInt32([BitConverter]::GetBytes([uint32]$v.Dword), 0)
            New-ItemProperty -LiteralPath $key -Name $n -PropertyType DWord -Value $signed -Force | Out-Null
        }
        else { New-ItemProperty -LiteralPath $key -Name $n -PropertyType String -Value $v.Str -Force | Out-Null }
    }
    catch { $failed++; Write-Host "[WARN] ${short}\${n}: $($_.Exception.Message)" }
}
if ($failed) { exit 1 }
