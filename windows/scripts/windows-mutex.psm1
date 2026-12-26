# Odysseus Windows single-instance Mutex helpers
# Compatible with Windows PowerShell 5.1 and PowerShell 7.

function New-OdysseusMutexLock {
    param([Parameter(Mandatory = $true)][string]$Name)

    $createdNew = $false
    $mutex = New-Object System.Threading.Mutex($true, $Name, [ref]$createdNew)
    $lock = [PSCustomObject]@{
        Mutex = $mutex
        IsOwner = [bool]$createdNew
        WasAbandoned = $false
        IsDisposed = $false
    }

    if (-not $lock.IsOwner) {
        [void](TryEnter-OdysseusMutex -Lock $lock)
    }

    return $lock
}

function TryEnter-OdysseusMutex {
    param([Parameter(Mandatory = $true)]$Lock)

    if ($Lock.IsDisposed) {
        throw "Cannot acquire a disposed Odysseus Mutex."
    }

    if ($Lock.IsOwner) {
        return $true
    }

    try {
        $acquired = $Lock.Mutex.WaitOne(0)
        if ($acquired) {
            $Lock.IsOwner = $true
        }
        return $acquired
    }
    catch [System.Threading.AbandonedMutexException] {
        # .NET grants ownership to the thread that receives this exception.
        $Lock.IsOwner = $true
        $Lock.WasAbandoned = $true
        return $true
    }
}

function Close-OdysseusMutexLock {
    param([Parameter(Mandatory = $true)]$Lock)

    if ($Lock.IsDisposed) {
        return
    }

    try {
        if ($Lock.IsOwner) {
            $Lock.Mutex.ReleaseMutex()
            $Lock.IsOwner = $false
        }
    }
    finally {
        $Lock.Mutex.Dispose()
        $Lock.IsDisposed = $true
    }
}

Export-ModuleMember -Function New-OdysseusMutexLock, TryEnter-OdysseusMutex, Close-OdysseusMutexLock
