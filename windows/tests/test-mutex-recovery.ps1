# Deterministic test for abandoned Mutex recovery using the launcher module.
# Compatible with Windows PowerShell 5.1 and PowerShell 7.
# Run from the repository root:
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\windows\tests\test-mutex-recovery.ps1
# Or use pwsh.exe instead of powershell.exe when running PowerShell 7.

$ErrorActionPreference = "Stop"
$modulePath = Join-Path $PSScriptRoot "..\..\scripts\windows-mutex.psm1"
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
$held = [System.Threading.Mutex]::new($false, $Name, [ref]$created)

if (-not $created) {
    throw "The test Mutex already existed; refusing to test an unexpected object."
}

# Explicitly acquire ownership before notifying the parent. This prevents the
# parent from killing the child before it actually owns the Mutex.
[void]$held.WaitOne()
Set-Content -LiteralPath $ReadyFile -Value "OWNED:$PID" -Encoding ASCII

# Keep the same PowerShell thread alive while it owns the Mutex.
while ($true) {
    [System.Threading.Thread]::Sleep(1000)
}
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

    $readyValue = (Get-Content -LiteralPath $readyFile -Raw).Trim()
    if ($readyValue -ne "OWNED:$($child.Id)") {
        throw "Child readiness marker is invalid. Expected OWNED:$($child.Id), received '$readyValue'."
    }

    Write-Host "      Child PID $($child.Id) confirmed ownership."
    Write-Host "[2/5] Confirming a second owner cannot acquire it while held..."
    $probe = New-OdysseusMutexLock -Name $mutexName
    if ($probe.IsOwner) {
        Close-OdysseusMutexLock -Lock $probe
        $probe = $null
        throw "A second process unexpectedly acquired a Mutex that was still held."
    }
    # Keep this non-owning handle open while the child is terminated.
    # Otherwise the kernel Mutex object can be destroyed when the child's
    # final handle closes, and the next constructor creates a brand-new
    # Mutex instead of observing abandonment on the original object.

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

    # The recovery helper now owns the abandoned Mutex; the probe only held
    # an additional handle and never owned it, so dispose that handle now.
    Close-OdysseusMutexLock -Lock $probe
    $probe = $null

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
