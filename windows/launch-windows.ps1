
#Requires -Version 5.1
<#
  Odysseus - Native Windows Launcher
  Includes:
  - Python and virtual environment setup
  - Dependency installation
  - First-time setup
  - CUDA detection
  - Native Windows process management
  - System Tray and health monitoring
#>

param(
    [int]$Port = 7000,
    [string]$BindHost = "127.0.0.1"
)

$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot

# ------------------------------------------------------------
# Single-instance and existing-server detection
# ------------------------------------------------------------

$baseUrl = "http://{0}:{1}" -f $BindHost, $Port
$healthUrl = "$baseUrl/api/health"
$mutexLock = $null
$mutex = $null
$ownsMutex = $false

$mutexModule = Join-Path $PSScriptRoot "scripts\windows-mutex.psm1"
Import-Module $mutexModule -Force -ErrorAction Stop

function Test-OdysseusHealth {
    try {
        Invoke-RestMethod -Uri $healthUrl -Method Get -TimeoutSec 2 -ErrorAction Stop | Out-Null
        return $true
    }
    catch {
        return $false
    }
}

function Test-OdysseusPortListening {
    $client = New-Object System.Net.Sockets.TcpClient

    try {
        $asyncResult = $client.BeginConnect($BindHost, $Port, $null, $null)

        if (-not $asyncResult.AsyncWaitHandle.WaitOne(500)) {
            return $false
        }

        $client.EndConnect($asyncResult)
        return $true
    }
    catch {
        return $false
    }
    finally {
        $client.Dispose()
    }
}

# Derive a stable, installation-specific mutex name and attempt ownership.
$installPath = [System.IO.Path]::GetFullPath($PSScriptRoot).ToLowerInvariant()
$sha256 = [System.Security.Cryptography.SHA256]::Create()

try {
    $pathBytes = [System.Text.Encoding]::UTF8.GetBytes($installPath)
    $pathHash = [BitConverter]::ToString($sha256.ComputeHash($pathBytes)).Replace("-", "")
}
finally {
    $sha256.Dispose()
}

$mutexName = "Local\Odysseus-$pathHash"
$mutexLock = New-OdysseusMutexLock -Name $mutexName
$mutex = $mutexLock.Mutex
$ownsMutex = $mutexLock.IsOwner

# Only the Mutex owner may decide whether to attach to or start the server.
# This prevents a healthy server left behind by a crashed launcher from bypassing
# single-instance recovery.
$serverAlreadyRunning = $false
if ($ownsMutex -and (Test-OdysseusHealth)) {
    $serverAlreadyRunning = $true
    Write-Host "An Odysseus server is already healthy. Recovering launcher management without starting another server."
}

if (-not $ownsMutex) {
    Write-Host "Another Odysseus launcher is active. Waiting for its server or for the lock to become available..."

    $deadline = [DateTime]::UtcNow.AddSeconds(45)
    while ([DateTime]::UtcNow -lt $deadline) {
        # Attempt the lock before checking health: an abandoned Mutex must be
        # recovered even when the orphaned server still responds successfully.
        if (TryEnter-OdysseusMutex -Lock $mutexLock) {
            $ownsMutex = $true
            if ($mutexLock.WasAbandoned) {
                Write-Warning "Recovered the Odysseus single-instance lock abandoned by a crashed launcher."
            }
            break
        }

        if (Test-OdysseusHealth) {
            Write-Host "An Odysseus server is healthy and its launcher still owns the Mutex. No second launcher will be started."
            Close-OdysseusMutexLock -Lock $mutexLock
            exit 0
        }

        Start-Sleep -Seconds 2
    }

    if (-not $ownsMutex) {
        Write-Warning "The existing launcher still holds the single-instance lock, but its server is not healthy."
        Write-Warning "No second server was started. Check the existing Odysseus instance and try again."
        Close-OdysseusMutexLock -Lock $mutexLock
        exit 1
    }
}

# A launcher that acquired an abandoned Mutex may inherit a still-healthy server.
# Detect it only after ownership is secured, then restore management instead of
# starting a duplicate process.
if ($ownsMutex -and -not $serverAlreadyRunning -and (Test-OdysseusHealth)) {
    $serverAlreadyRunning = $true
    Write-Host "An Odysseus server is already healthy. Recovering launcher management without starting another server."
}

# Do not bind to a port owned by another service or a broken instance.
if (-not $serverAlreadyRunning -and (Test-OdysseusPortListening)) {
    Write-Host ""
    Write-Host "ERROR: Port $Port is already in use, but it is not serving a healthy Odysseus instance." -ForegroundColor Red
    Write-Host "No new server was started. Check the process using this port."
    Close-OdysseusMutexLock -Lock $mutexLock
    exit 1
}

# ------------------------------------------------------------
# Helper functions
# ------------------------------------------------------------

function Write-Step($msg) {
    Write-Host ""
    Write-Host ("==> " + $msg) -ForegroundColor Cyan
}

function Fail($msg) {
    Write-Host ""
    Write-Host ("ERROR: " + $msg) -ForegroundColor Red
    Write-Host ""
    Read-Host "Press Enter to exit"
    exit 1
}

function Test-WindowsBashStub($path) {
    if (-not $path) {
        return $false
    }

    $lowered = $path.ToLowerInvariant()

    foreach ($stub in @(
        "system32\bash.exe",
        "sysnative\bash.exe",
        "windowsapps\bash.exe"
    )) {
        if ($lowered.Contains($stub)) {
            return $true
        }
    }

    return $false
}

function Find-GitBash {
    $cmd = Get-Command bash -ErrorAction SilentlyContinue

    if ($cmd -and -not (Test-WindowsBashStub $cmd.Source)) {
        return $cmd.Source
    }

    $roots = @()

    foreach ($name in @(
        "ProgramFiles",
        "ProgramW6432",
        "ProgramFiles(x86)",
        "LocalAppData"
    )) {
        $base = [Environment]::GetEnvironmentVariable($name)

        if ($base) {
            $roots += (Join-Path $base "Git")

            if ($name -eq "LocalAppData") {
                $roots += (Join-Path $base "Programs\Git")
            }
        }
    }

    $roots += @(
        "C:\Program Files\Git",
        "C:\Program Files (x86)\Git"
    )

    foreach ($root in ($roots | Select-Object -Unique)) {
        foreach ($relative in @(
            "bin\bash.exe",
            "usr\bin\bash.exe"
        )) {
            $candidate = Join-Path $root $relative

            if (Test-Path $candidate) {
                return $candidate
            }
        }
    }

    return $null
}

# ------------------------------------------------------------
# 1. Locate supported Python
# ------------------------------------------------------------

Write-Step "Checking for Python"

function Get-PythonVersionText($launcher, $launcherArgs) {
    try {
        return (& $launcher @launcherArgs -c "import sys; print('.'.join(map(str, sys.version_info[:3])))" 2>$null).Trim()
    }
    catch {
        return $null
    }
}

function Test-SupportedPythonVersion($ver) {
    if (-not $ver) {
        return $false
    }

    $parts = $ver.Split('.')

    if ($parts.Length -lt 3) {
        return $false
    }

    try {
        $major = [int]$parts[0]
        $minor = [int]$parts[1]
        $patch = [int]$parts[2]
    }
    catch {
        return $false
    }

    return (
        ($major -gt 3) -or
        ($major -eq 3 -and $minor -gt 11) -or
        ($major -eq 3 -and $minor -eq 11 -and $patch -ge 5)
    )
}

$pyExe = $null
$pyArgs = @()
$pyVersion = $null

$pyLauncher = Get-Command py -ErrorAction SilentlyContinue

if ($pyLauncher) {
    foreach ($v in @("-3.14", "-3.13", "-3.12", "-3.11")) {
        $ver = Get-PythonVersionText $pyLauncher.Source @($v)

        if (Test-SupportedPythonVersion $ver) {
            $pyExe = $pyLauncher.Source
            $pyArgs = @($v)
            $pyVersion = $ver
            break
        }
    }
}

if (-not $pyExe) {
    $pythonCmd = Get-Command python -ErrorAction SilentlyContinue

    if ($pythonCmd) {
        $ver = Get-PythonVersionText $pythonCmd.Source @()

        if (Test-SupportedPythonVersion $ver) {
            $pyExe = $pythonCmd.Source
            $pyVersion = $ver
        }
    }
}

if ($pyExe -like "*WindowsApps*python.exe") {
    $pyCmd = Get-Command py -ErrorAction SilentlyContinue

    if ($pyCmd) {
        $ver = Get-PythonVersionText $pyCmd.Source @("-3.11")

        if (Test-SupportedPythonVersion $ver) {
            $pyExe = $pyCmd.Source
            $pyArgs = @("-3.11")
            $pyVersion = $ver
        }
    }
}

if (-not $pyExe) {
    Fail "Couldn't find Python 3.11.5+ for Windows setup. Install Python from https://www.python.org/downloads/ and retry."
}

$pythonLabel = (
    "Using Python {0}: {1} {2}" -f
    $pyVersion,
    $pyExe,
    ($pyArgs -join ' ')
).TrimEnd()

Write-Host $pythonLabel

# ------------------------------------------------------------
# 2. Create or verify virtual environment
# ------------------------------------------------------------

$venvPy = Join-Path $PSScriptRoot "venv\Scripts\python.exe"

if (-not (Test-Path $venvPy)) {
    Write-Step "Creating virtual environment (venv)"

    & $pyExe @pyArgs -m venv venv

    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $venvPy)) {
        Fail "Failed to create the virtual environment."
    }
}
else {
    $venvVer = Get-PythonVersionText $venvPy @()

    if (-not (Test-SupportedPythonVersion $venvVer)) {
        $detected = if ($venvVer) {
            $venvVer
        }
        else {
            "unknown"
        }

        Fail (
            "Existing venv uses Python {0}, which is below the minimum supported 3.11.5. Remove the venv folder and retry." -f
            $detected
        )
    }

    Write-Host (
        "venv already exists (Python {0}) - skipping creation." -f
        $venvVer
    )
}

# ------------------------------------------------------------
# 3. Install dependencies
# ------------------------------------------------------------

Write-Step "Installing dependencies (first run can take a few minutes)"

& $venvPy -m pip install `
    --quiet `
    --require-hashes `
    --only-binary=:all: `
    --no-deps `
    -r requirements-bootstrap.txt

if ($LASTEXITCODE -ne 0) {
    Fail "TLS dependency bootstrap failed."
}

& $venvPy -m pip install -r requirements.txt

if ($LASTEXITCODE -ne 0) {
    Fail "Dependency install failed. Scroll up for the pip error."
}

# ------------------------------------------------------------
# 4. First-time setup
# ------------------------------------------------------------

Write-Step "Running first-time setup"

& $venvPy setup.py

if ($LASTEXITCODE -ne 0) {
    Fail "setup.py failed."
}

# ------------------------------------------------------------
# 5. Git Bash detection
# ------------------------------------------------------------

if (-not (Find-GitBash)) {
    Write-Host ""
    Write-Host "NOTE: Git Bash (bash.exe) was not found on PATH." -ForegroundColor Yellow
    Write-Host "      The core app works without it." -ForegroundColor Yellow
    Write-Host "      For full Cookbook background downloads and agent shell tool," -ForegroundColor Yellow
    Write-Host "      install Git for Windows:" -ForegroundColor Yellow
    Write-Host "      https://git-scm.com/download/win" -ForegroundColor Yellow
}

# ------------------------------------------------------------
# 6. CUDA detection
# ------------------------------------------------------------

$cudaBase = "C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA"

if (Test-Path $cudaBase) {
    $cudaBest = Get-ChildItem $cudaBase -Directory -ErrorAction SilentlyContinue |
        Where-Object {
            Test-Path (Join-Path $_.FullName "bin")
        } |
        Sort-Object {
            try {
                [version]($_.Name -replace "^v", "")
            }
            catch {
                [version]"0.0"
            }
        } -Descending |
        Select-Object -First 1

    if ($cudaBest) {
        $env:CUDA_PATH = $cudaBest.FullName

        Write-Host (
            "Using CUDA_PATH = " + $cudaBest.FullName
        ) -ForegroundColor Cyan
    }
}

# ------------------------------------------------------------
# 7. Native Windows server and System Tray
# ------------------------------------------------------------

$env:APP_BIND = $BindHost
$env:APP_PORT = $Port

$versionUrl = "$baseUrl/api/version"

$githubCommitUrl = "https://api.github.com/repos/odysseus-dev/odysseus/commits/dev"

$processModule = Join-Path $PSScriptRoot "scripts\windows-process.psm1"
$trayModule = Join-Path $PSScriptRoot "scripts\windows-tray.psm1"

$serverProcess = $null
$tray = $null

$state = @{
    Stopping = $false
    TrayDisposed = $false
    HealthFailures = 0
    HasHealthy = [bool]$serverAlreadyRunning
    ProcessExitReported = $false
    Tray = $null
}

try {
    # Load modules.
    Import-Module $processModule -Force -ErrorAction Stop
    Import-Module $trayModule -Force -ErrorAction Stop

    # Recheck immediately before binding. If an abandoned launcher left a healthy
    # server behind, attach the tray to that process instead of starting a duplicate.
    if (Test-OdysseusHealth) {
        $serverAlreadyRunning = $true
        $state.HasHealthy = $true
    }

    if ($serverAlreadyRunning) {
        $listeners = @(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction Stop |
            Where-Object {
                $_.LocalAddress -eq $BindHost -or
                $_.LocalAddress -eq "0.0.0.0" -or
                $_.LocalAddress -eq "::"
            } |
            Select-Object -ExpandProperty OwningProcess -Unique)

        if ($listeners.Count -ne 1) {
            throw "Odysseus is healthy, but its listening process could not be identified unambiguously. The existing server was left untouched."
        }

        $serverProcess = Get-Process -Id ([int]$listeners[0]) -ErrorAction Stop
        Write-Host "Attached to the existing Odysseus server. PID: $($serverProcess.Id)"
    }
    else {
        if (Test-OdysseusPortListening) {
            throw "Port $Port became occupied during setup. Refusing to start a second server."
        }

        # Start server.
        Write-Step "Starting Odysseus server..."

        $serverProcess = Start-OdysseusServer `
            -PythonPath $venvPy `
            -WorkingDirectory $PSScriptRoot

        Write-Host (
            "Odysseus process started. PID: {0}" -f
            $serverProcess.Id
        )
    }

    Write-Host "Waiting for application health check..."
    Write-Host ""

    # Native console visibility control.
    if (-not ("Odysseus.ConsoleWindow" -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

namespace Odysseus
{
    public static class ConsoleWindow
    {
        [DllImport("kernel32.dll")]
        public static extern IntPtr GetConsoleWindow();

        [DllImport("user32.dll")]
        public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
        [DllImport("user32.dll")]
        public static extern bool IsWindowVisible(IntPtr hWnd);
    }
}
'@
    }

    # --------------------------------------------------------
    # Manual version check
    # --------------------------------------------------------

    $onCheckVersion = {
        try {
            $localInfo = Invoke-RestMethod `
                -Uri $versionUrl `
                -Method Get `
                -TimeoutSec 10 `
                -ErrorAction Stop

            $localCommit = [string]$localInfo.source_commit

            if ([string]::IsNullOrWhiteSpace($localCommit)) {
                [System.Windows.Forms.MessageBox]::Show(
                    "Odysseus is running, but source commit information is unavailable.",
                    "Odysseus version",
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Information
                ) | Out-Null

                return
            }

            $remoteInfo = Invoke-RestMethod `
                -Uri $githubCommitUrl `
                -Method Get `
                -Headers @{
                    "User-Agent" = "Odysseus-Windows-Launcher"
                } `
                -TimeoutSec 15 `
                -ErrorAction Stop

            $remoteCommit = [string]$remoteInfo.sha

            if ([string]::IsNullOrWhiteSpace($remoteCommit)) {
                throw "Could not retrieve the latest upstream commit."
            }

            $localShort = $localCommit.Substring(
                0,
                [Math]::Min(7, $localCommit.Length)
            )

            $remoteShort = $remoteCommit.Substring(
                0,
                [Math]::Min(7, $remoteCommit.Length)
            )

            if ($localCommit -eq $remoteCommit) {
                $message = (
                    "Odysseus is up to date.`n`n" +
                    "Commit: $localShort"
                )
            }
            else {
                $message = (
                    "A different upstream version is available.`n`n" +
                    "Local commit: $localShort`n" +
                    "Latest dev commit: $remoteShort`n`n" +
                    "No files have been downloaded or updated."
                )
            }

            [System.Windows.Forms.MessageBox]::Show(
                $message,
                "Odysseus version",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Information
            ) | Out-Null
        }
        catch {
            [System.Windows.Forms.MessageBox]::Show(
                "Version check failed:`n$($_.Exception.Message)",
                "Odysseus version",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            ) | Out-Null
        }
    }.GetNewClosure()

    # --------------------------------------------------------
    # Graceful exit
    # --------------------------------------------------------

    $onExit = {
        if ($state.Stopping) {
            return
        }

        $state.Stopping = $true

        Set-OdysseusTrayStatus `
            -Tray $state.Tray `
            -State "Stopping" `
            -Message "Shutting down..."

        Write-Host ""
        Write-Step "Stopping Odysseus..."

        $stopped = $false

        try {
            $stopped = Stop-OdysseusServer `
                -Process $serverProcess `
                -TimeoutSeconds 90
        }
        catch {
            Write-Warning $_.Exception.Message
        }

        if ($stopped) {
            Stop-OdysseusTray -Tray $state.Tray
            $state.TrayDisposed = $true
        }
        else {
            $state.Stopping = $false

            Set-OdysseusTrayStatus `
                -Tray $state.Tray `
                -State "Error" `
                -Message "Shutdown failed - try again"

            if ($state.Tray.Timer) {
                $state.Tray.Timer.Interval = 5000
            }

            [System.Windows.Forms.MessageBox]::Show(
                "Odysseus could not shut down gracefully.`n`n" +
                "No forced termination was performed. You can try Exit Odysseus again.",
                "Odysseus shutdown",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            ) | Out-Null
        }
    }.GetNewClosure()

    # --------------------------------------------------------
    # Create Tray
    # --------------------------------------------------------

    $tray = New-OdysseusTray `
        -Url $baseUrl `
        -OnCheckVersion $onCheckVersion `
        -OnExit $onExit

    $state.Tray = $tray

    Set-OdysseusTrayStatus `
        -Tray $tray `
        -State "Starting" `
        -Message "Waiting for health check"

    # --------------------------------------------------------
    # Health monitoring
    # --------------------------------------------------------

$onTick = {
    if ($state.Stopping) {
        return
    }

    try {
        # Check whether the server process is still alive.
        $serverProcess.Refresh()

        if ($serverProcess.HasExited) {
            if (-not $state.ProcessExitReported) {
                $state.ProcessExitReported = $true
                $state.HealthFailures = 3

            Set-OdysseusTrayStatus `
                -Tray $state.Tray `
                -State "Error" `
                -Message "Server process has stopped"

            Write-Warning "Odysseus server process has exited."
        }

        # Stop periodic health checks. Keep Tray available for Exit.
        if ($state.Tray.Timer) {
        $state.Tray.Timer.Stop()
        }

        return
    }

        Invoke-RestMethod `
                -Uri $healthUrl `
                -Method Get `
                -TimeoutSec 3 `
                -ErrorAction Stop | Out-Null

            $state.HealthFailures = 0

            Set-OdysseusTrayStatus `
                -Tray $state.Tray `
                -State "Running"

            if (-not $state.HasHealthy) {
                $state.HasHealthy = $true
                    try {
                        Start-Process -FilePath $baseUrl -ErrorAction Stop
                        Write-Step "Opened Odysseus in the default browser."
                    }
                    catch {
                        Write-Warning "Could not open the default browser: $($_.Exception.Message)"
                    }


                if ($state.Tray.Timer) {
                    $state.Tray.Timer.Interval = 30000
                }

                # Hide console only after successful health check.
                $consoleHandle = [Odysseus.ConsoleWindow]::GetConsoleWindow()
                Write-Step "Console handle: $consoleHandle"

                if ($consoleHandle -ne [IntPtr]::Zero) {
                    [Odysseus.ConsoleWindow]::ShowWindow(
                        $consoleHandle,
                        0
                    ) | Out-Null

                    Start-Sleep -Milliseconds 500

                    $windowVisible = [Odysseus.ConsoleWindow]::IsWindowVisible(
                        $consoleHandle
                    )

                    Write-Step "Launcher PID: $PID"
                    Write-Step "Console handle: $consoleHandle"
                    Write-Step "Console visibility: $windowVisible"

                    $processInfo = Get-Process -Id $PID
                    Write-Step "Launcher MainWindowHandle: $($processInfo.MainWindowHandle)"
                }
            }
            elseif ($state.Tray.Timer) {
                $state.Tray.Timer.Interval = 30000
            }
        }
        catch {
            $state.HealthFailures++

            if ($state.Tray.Timer) {
                $state.Tray.Timer.Interval = 5000
            }

            if ($state.HealthFailures -ge 3) {
                Set-OdysseusTrayStatus `
                    -Tray $state.Tray `
                    -State "Error" `
                    -Message "Health check failed"
            }
            else {
                Set-OdysseusTrayStatus `
                    -Tray $state.Tray `
                    -State "Starting" `
                    -Message "Checking application..."
            }
        }
    }.GetNewClosure()

    # --------------------------------------------------------
    # Start Tray event loop
    # --------------------------------------------------------

    Write-Host "System Tray manager started."
    Write-Host ""

    Start-OdysseusTrayLoop `
        -Tray $tray `
        -OnTick $onTick `
        -IntervalMs 3000
}
finally {
    $serverStopped = $true

    # --------------------------------------------------------
    # Verify and attempt graceful server shutdown
    # --------------------------------------------------------

    if ($serverProcess) {
        try {
            $serverProcess.Refresh()

            if (-not $serverProcess.HasExited) {
                Write-Warning (
                    "Tray manager ended. Attempting graceful server shutdown..."
                )

                $shutdownResult = Stop-OdysseusServer `
                    -Process $serverProcess `
                    -TimeoutSeconds 90

                $serverProcess.Refresh()

                $serverStopped = $serverProcess.HasExited
            }
        }
        catch {
            Write-Warning (
                "Server shutdown check failed: {0}" -f
                $_.Exception.Message
            )

            try {
                $serverProcess.Refresh()
                $serverStopped = $serverProcess.HasExited
            }
            catch {
                $serverStopped = $false
            }
        }
    }

    # --------------------------------------------------------
    # Clean up Tray only after server has stopped
    # --------------------------------------------------------

    if ($serverStopped) {
        if ($tray -and -not $state.TrayDisposed) {
            try {
                Stop-OdysseusTray -Tray $tray
                $state.TrayDisposed = $true
            }
            catch {
                Write-Warning (
                    "Tray cleanup encountered an error: {0}" -f
                    $_.Exception.Message
                )
            }
        }
    }
    else {
        # Keep the existing Tray alive so the user can retry Exit.
        Write-Warning (
            "Odysseus is still running. Keeping System Tray active."
        )

        Set-OdysseusTrayStatus `
            -Tray $tray `
            -State "Error" `
            -Message "Server still running - try Exit again"

        # Re-enter the message loop using the existing Tray and timer.
        # Do not create another NotifyIcon or another timer.
        while (-not $state.TrayDisposed) {
            try {
                [System.Windows.Forms.Application]::Run()
            }
            catch {
                Write-Warning (
                    "Tray message loop failed: {0}" -f
                    $_.Exception.Message
                )
                break
            }

            if ($state.TrayDisposed) {
                break
            }

            # If the server stopped externally, cleanup is now safe.
            try {
                $serverProcess.Refresh()

                if ($serverProcess.HasExited) {
                    Stop-OdysseusTray -Tray $tray
                    $state.TrayDisposed = $true
                    break
                }
            }
            catch {
                Write-Warning $_.Exception.Message
            }

            Set-OdysseusTrayStatus `
                -Tray $tray `
                -State "Error" `
                -Message "Server still running - try Exit again"
        }
    }

    if ($mutexLock) {
        try {
            Close-OdysseusMutexLock -Lock $mutexLock
        }
        catch {
            Write-Warning "Could not release the Odysseus single-instance lock: $($_.Exception.Message)"
        }
    }
}
