# Deterministic test for abandoned Mutex recovery using the launcher module.
# Compatible with Windows PowerShell 5.1 and PowerShell 7.
# Run from the repository root:
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\windows\tests\test-mutex-recovery.ps1
# Or use pwsh.exe instead of powershell.exe when running PowerShell 7.

$ErrorActionPreference = "Stop"
$modulePath = Join-Path (Split-Path -Parent $PSScriptRoot) "scripts\windows-mutex.psm1"
Import-Module $modulePath -Force -ErrorAction Stop

$mutexName = "Local\Odysseus-Mutex-Recovery-Test-$([guid]::NewGuid().ToString('N'))"
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("OdysseusMutexTest-" + [guid]::NewGuid().ToString("N"))
$readyFile = Join-Path $tempRoot "ready.txt"
$childScript = Join-Path $tempRoot "hold-mutex.ps1"
$child = $null
$testLock = $null
$probe = $null
$finalLock = $null

New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null

@'
param([string]$Name, [string]$ReadyFile)
$ErrorActionPreference = "Stop"
$created = $false
$held = New-Object System.Threading.Mutex($true, $Name, [ref]$created)
Set-Content -LiteralPath $ReadyFile -Value "OWNED" -Encoding ASCII
while ($true) { Start-Sleep -Seconds 1 }
'@ | Set-Content -LiteralPath $childScript -Encoding UTF8

try {
    Write-Host "[1/5] Starting a child process that owns the Mutex..."

    $hostExecutable = (Get-Process -Id $PID).Path
    if ([string]::IsNullOrWhiteSpace($hostExecutable) -or -not (Test-Path -LiteralPath $hostExecutable)) {
        throw "Could not determine the current PowerShell executable."
    }

    $argumentLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}" "{1}" "{2}"' -f $childScript, $mutexName, $readyFile
    $child = Start-Process -FilePath $hostExecutable -ArgumentList $argumentLine -PassThru -WindowStyle Hidden

    $deadline = [DateTime]::UtcNow.AddSeconds(15)
    while (-not (Test-Path -LiteralPath $readyFile) -and [DateTime]::UtcNow -lt $deadline) {
        if ($child.HasExited) {
            throw "Child PowerShell process exited before acquiring the Mutex."
        }
        Start-Sleep -Milliseconds 100
    }

    if (-not (Test-Path -LiteralPath $readyFile)) {
        throw "Child process did not acquire the Mutex within 15 seconds."
    }

    Write-Host "[2/5] Confirming a second owner cannot acquire it while held..."
    $probe = New-OdysseusMutexLock -Name $mutexName
    if ($probe.IsOwner) {
        Close-OdysseusMutexLock -Lock $probe
        $probe = $null
        throw "A second process unexpectedly acquired a Mutex that was still held."
    }
    Close-OdysseusMutexLock -Lock $probe
    $probe = $null

    Write-Host "[3/5] Force-terminating the owner while it still holds the Mutex..."
    Stop-Process -Id $child.Id -Force
    $child.WaitForExit()
    Start-Sleep -Milliseconds 300

    Write-Host "[4/5] Calling the launcher Mutex helper to recover ownership..."
    $testLock = New-OdysseusMutexLock -Name $mutexName
    if (-not $testLock.IsOwner) {
        throw "FAIL: Mutex was not acquired after the original owner crashed."
    }
    if (-not $testLock.WasAbandoned) {
        throw "FAIL: AbandonedMutexException was not observed."
    }

    Write-Host "[5/5] Releasing the recovered Mutex and verifying clean reacquisition..."
    Close-OdysseusMutexLock -Lock $testLock
    $testLock = $null

    $finalLock = New-OdysseusMutexLock -Name $mutexName
    if (-not $finalLock.IsOwner) {
        throw "FAIL: Mutex could not be acquired after clean release."
    }
    Close-OdysseusMutexLock -Lock $finalLock
    $finalLock = $null

    Write-Host ""
    Write-Host "PASS: exclusion, crash abandonment, recovery, and clean release all passed." -ForegroundColor Green
}
finally {
    foreach ($lock in @($probe, $testLock, $finalLock)) {
        if ($null -ne $lock) {
            try { Close-OdysseusMutexLock -Lock $lock } catch {}
        }
    }

    if ($child -and -not $child.HasExited) {
        Stop-Process -Id $child.Id -Force -ErrorAction SilentlyContinue
    }

    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
