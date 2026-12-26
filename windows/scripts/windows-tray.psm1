
# Odysseus Windows System Tray
# Compatible with Windows PowerShell 5.1

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

function New-OdysseusTray {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url,

        [Parameter(Mandatory = $true)]
        [scriptblock]$OnCheckVersion,

        [Parameter(Mandatory = $true)]
        [scriptblock]$OnExit
    )

    if ([Threading.Thread]::CurrentThread.ApartmentState -ne "STA") {
        throw "Odysseus Tray requires an STA PowerShell thread."
    }

    $menu = New-Object System.Windows.Forms.ContextMenuStrip

$statusItem = New-Object System.Windows.Forms.ToolStripMenuItem(
    "Status: Starting"
)
$statusItem.Enabled = $false

$openItem = New-Object System.Windows.Forms.ToolStripMenuItem(
    "Open"
)

$versionItem = New-Object System.Windows.Forms.ToolStripMenuItem(
    "Check version"
)

$exitItem = New-Object System.Windows.Forms.ToolStripMenuItem(
    "Exit"
)

    $openHandler = {
        Start-Process -FilePath $Url
    }.GetNewClosure()

    $versionHandler = {
        & $OnCheckVersion
    }.GetNewClosure()

    $exitHandler = {
        & $OnExit
    }.GetNewClosure()

    $openItem.add_Click($openHandler)
    $versionItem.add_Click($versionHandler)
    $exitItem.add_Click($exitHandler)

    $menu.Items.Add($statusItem) | Out-Null
    $menu.Items.Add($openItem) | Out-Null
    $menu.Items.Add($versionItem) | Out-Null
    $menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null
    $menu.Items.Add($exitItem) | Out-Null

$icon = New-Object System.Windows.Forms.NotifyIcon

$repoRoot = Split-Path -Parent $PSScriptRoot
$iconPath = Join-Path $repoRoot "static\icon.ico"

if (-not (Test-Path -LiteralPath $iconPath -PathType Leaf)) {
    throw "Odysseus icon not found: $iconPath"
}

$icon.Icon = New-Object System.Drawing.Icon($iconPath)
$icon.Text = "Odysseus - Starting"
    $icon.ContextMenuStrip = $menu
    $icon.Visible = $true

    $icon.add_DoubleClick($openHandler)

    return [PSCustomObject]@{
        Icon = $icon
        Menu = $menu
        StatusItem = $statusItem
        Timer = $null
    }
}

function Set-OdysseusTrayStatus {
    param(
        [Parameter(Mandatory = $true)]
        $Tray,

        [Parameter(Mandatory = $true)]
        [string]$State,

        [string]$Message = ""
    )

    $display = if ($Message) {
        "Status: $State - $Message"
    } else {
        "Status: $State"
    }

    $Tray.StatusItem.Text = $display

    $tooltip = "Odysseus - $State"
    if ($tooltip.Length -gt 63) {
        $tooltip = $tooltip.Substring(0, 63)
    }

    $Tray.Icon.Text = $tooltip
}

function Start-OdysseusTrayLoop {
    param(
        [Parameter(Mandatory = $true)]
        $Tray,

        [scriptblock]$OnTick,

        [int]$IntervalMs = 1000
    )

    if ([Threading.Thread]::CurrentThread.ApartmentState -ne "STA") {
        throw "Tray message loop requires STA."
    }

    if ($OnTick) {
        $timer = New-Object System.Windows.Forms.Timer
        $timer.Interval = $IntervalMs

        $tickHandler = {
            & $OnTick
        }.GetNewClosure()

        $timer.add_Tick($tickHandler)
        $timer.Start()

        $Tray.Timer = $timer
    }

    [System.Windows.Forms.Application]::Run()
}

function Stop-OdysseusTray {
    param(
        [Parameter(Mandatory = $true)]
        $Tray
    )

    if ($Tray.Timer) {
        $Tray.Timer.Stop()
        $Tray.Timer.Dispose()
    }

    $Tray.Icon.Visible = $false
    $Tray.Icon.Dispose()
    $Tray.Menu.Dispose()

    [System.Windows.Forms.Application]::ExitThread()
}

Export-ModuleMember -Function `
    New-OdysseusTray, `
    Set-OdysseusTrayStatus, `
    Start-OdysseusTrayLoop, `
    Stop-OdysseusTray
