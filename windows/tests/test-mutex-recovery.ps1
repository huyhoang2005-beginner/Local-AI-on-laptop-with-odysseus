# Deterministic test for abandoned Mutex recovery using the launcher module.
# Run from the repository root:
# powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\windows\tests\test-mutex-recovery.ps1

$ErrorActionPreference = "Stop"
$modulePath = Join-Path $PSScriptRoot "..\..\scripts\windows-mutex.psm1"
Import-Module $modulePath -Force -ErrorAction Stop

$mutexName = "Local\Odysseus-Mutex-Recovery-Test-$([guid]::NewGuid().ToString('N'))"
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ("OdysseusMutexTest-" + [guid]::NewGuid().ToString("N"))
$readyFile = Join-Path $tempRoot "ready.txt"
$workerSource = Join-Path $tempRoot "MutexWorker.cs"
$workerExe = Join-Path $tempRoot "MutexWorker.exe"
$child = $null
$probe = $null
$testLock = $null
$finalLock = $null

New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null

# Use a compiled .NET worker rather than a PowerShell child. This guarantees
# that the same dedicated managed thread owns the Mutex until the process dies.
@'
using System;
using System.Diagnostics;
using System.IO;
using System.Threading;

public static class MutexWorker
{
    public static int Main(string[] args)
    {
        if (args.Length != 2) return 2;

        bool createdNew;
        using (Mutex mutex = new Mutex(false, args[0], out createdNew))
        {
            if (!createdNew) return 3;

            mutex.WaitOne();
            File.WriteAllText(args[1], "OWNED:" + Process.GetCurrentProcess().Id);
            Thread.Sleep(Timeout.Infinite);
        }

        return 0;
    }
}
'@ | Set-Content -LiteralPath $workerSource -Encoding UTF8

try {
    Write-Host "[1/5] Compiling a dedicated .NET Mutex owner..."
    Add-Type -Path $workerSource -OutputAssembly $workerExe -OutputType ConsoleApplication -ErrorAction Stop

    Write-Host "[2/5] Starting the child process and confirming Mutex ownership..."
    $child = Start-Process -FilePath $workerExe -ArgumentList ('"{0}" "{1}"' -f $mutexName, $readyFile) -PassThru -WindowStyle Hidden

    $deadline = [DateTime]::UtcNow.AddSeconds(15)
    while (-not (Test-Path -LiteralPath $readyFile) -and [DateTime]::UtcNow -lt $deadline) {
        if ($child.HasExited) {
            throw "Child worker exited before acquiring the Mutex (exit code $($child.ExitCode))."
        }
        Start-Sleep -Milliseconds 100
    }

    if (-not (Test-Path -LiteralPath $readyFile)) {
        throw "Child worker did not acquire the Mutex within 15 seconds."
    }

    $readyValue = (Get-Content -LiteralPath $readyFile -Raw).Trim()
    if ($readyValue -ne "OWNED:$($child.Id)") {
        throw "Worker readiness marker is invalid. Expected OWNED:$($child.Id), received '$readyValue'."
    }
    Write-Host "      Child PID $($child.Id) confirmed ownership."

    Write-Host "[3/5] Confirming exclusion, then terminating the owner..."
    $probe = New-OdysseusMutexLock -Name $mutexName
    if ($probe.IsOwner) {
        throw "A second owner unexpectedly acquired a Mutex that was still held."
    }

    # Keep a non-owning handle open so Windows cannot destroy the named object
    # when the child process exits.
    Stop-Process -Id $child.Id -Force
    $child.WaitForExit()

    Write-Host "[4/5] Recovering the abandoned Mutex through the launcher helper..."
    $testLock = New-OdysseusMutexLock -Name $mutexName
    if (-not $testLock.IsOwner) {
        throw "FAIL: Mutex was not acquired after the original owner crashed."
    }
    if (-not $testLock.WasAbandoned) {
        throw "FAIL: AbandonedMutexException was not observed."
    }

    Close-OdysseusMutexLock -Lock $probe
    $probe = $null

    Write-Host "[5/5] Releasing and reacquiring the Mutex cleanly..."
    Close-OdysseusMutexLock -Lock $testLock
    $testLock = $null

    $finalLock = New-OdysseusMutexLock -Name $mutexName
    if (-not $finalLock.IsOwner -or $finalLock.WasAbandoned) {
        throw "FAIL: Mutex could not be acquired normally after recovery."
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
