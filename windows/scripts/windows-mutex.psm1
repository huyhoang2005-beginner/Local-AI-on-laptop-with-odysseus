# Odysseus Windows single-instance Mutex helpers
# Compatible with Windows PowerShell 5.1.

function New-OdysseusMutexLock {
    param([Parameter(Mandatory = $true)][string]$Name)
    $createdNew = $false
    $mutex = [System.Threading.Mutex]::new($true, $Name, [ref]$createdNew)
    $lock = [PSCustomObject]@{ Mutex = $mutex; IsOwner = [bool]$createdNew; WasAbandoned = $false }
    if (-not $lock.IsOwner) { [void](TryEnter-OdysseusMutex -Lock $lock) }
    return $lock
}

function TryEnter-OdysseusMutex {
    param([Parameter(Mandatory = $true)]$Lock)
    if ($Lock.IsOwner) { return $true }
    try {
        $acquired = $Lock.Mutex.WaitOne(0)
        if ($acquired) { $Lock.IsOwner = $true }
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
    if ($Lock.IsOwner) {
        try { $Lock.Mutex.ReleaseMutex() }
        finally { $Lock.IsOwner = $false }
    }
    $Lock.Mutex.Dispose()
}

Export-ModuleMember -Function New-OdysseusMutexLock, TryEnter-OdysseusMutex, Close-OdysseusMutexLock
