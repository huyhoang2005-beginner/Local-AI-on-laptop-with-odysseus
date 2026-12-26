
# Odysseus Windows Process Manager
# Compatible with Windows PowerShell 5.1

if (-not ("Odysseus.NativeProcess" -as [type])) {

    Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;

namespace Odysseus
{
    public static class NativeProcess
    {
        private const uint CREATE_NEW_PROCESS_GROUP = 0x00000200;
        private const int STARTF_USESTDHANDLES = 0x00000100;

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct STARTUPINFO
        {
            public int cb;
            public string lpReserved;
            public string lpDesktop;
            public string lpTitle;
            public int dwX;
            public int dwY;
            public int dwXSize;
            public int dwYSize;
            public int dwXCountChars;
            public int dwYCountChars;
            public int dwFillAttribute;
            public int dwFlags;
            public short wShowWindow;
            public short cbReserved2;
            public IntPtr lpReserved2;
            public IntPtr hStdInput;
            public IntPtr hStdOutput;
            public IntPtr hStdError;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct PROCESS_INFORMATION
        {
            public IntPtr hProcess;
            public IntPtr hThread;
            public int dwProcessId;
            public int dwThreadId;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr GetStdHandle(int handle);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode,
            SetLastError = true)]
        private static extern bool CreateProcess(
            string applicationName,
            StringBuilder commandLine,
            IntPtr processAttributes,
            IntPtr threadAttributes,
            bool inheritHandles,
            uint creationFlags,
            IntPtr environment,
            string currentDirectory,
            ref STARTUPINFO startupInfo,
            out PROCESS_INFORMATION processInformation
        );

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GenerateConsoleCtrlEvent(
            uint controlEvent,
            uint processGroupId
        );

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool CloseHandle(IntPtr handle);

        public static int Start(string pythonPath, string arguments,
            string workingDirectory)
        {
            STARTUPINFO si = new STARTUPINFO();
            si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
            si.dwFlags = STARTF_USESTDHANDLES;
            si.hStdInput = GetStdHandle(-10);
            si.hStdOutput = GetStdHandle(-11);
            si.hStdError = GetStdHandle(-12);

            PROCESS_INFORMATION pi;

            StringBuilder commandLine = new StringBuilder(
                "\"" + pythonPath + "\" " + arguments
            );

            bool success = CreateProcess(
                pythonPath,
                commandLine,
                IntPtr.Zero,
                IntPtr.Zero,
                true,
                CREATE_NEW_PROCESS_GROUP,
                IntPtr.Zero,
                workingDirectory,
                ref si,
                out pi
            );

            if (!success)
            {
                throw new System.ComponentModel.Win32Exception(
                    Marshal.GetLastWin32Error()
                );
            }

            int processId = pi.dwProcessId;

            CloseHandle(pi.hThread);
            CloseHandle(pi.hProcess);

            return processId;
        }

        public static bool SendBreak(int processId)
        {
            return GenerateConsoleCtrlEvent(1, (uint)processId);
        }
    }
}
'@
}

function Start-OdysseusServer {
    param(
        [Parameter(Mandatory = $true)]
        [string]$PythonPath,

        [Parameter(Mandatory = $true)]
        [string]$WorkingDirectory
    )

    $resolvedPython = (Resolve-Path -LiteralPath $PythonPath `
        -ErrorAction Stop).Path

    $resolvedDirectory = (Resolve-Path -LiteralPath $WorkingDirectory `
        -ErrorAction Stop).Path

    $processId = [Odysseus.NativeProcess]::Start(
        $resolvedPython,
        "-m src.app_cli",
        $resolvedDirectory
    )

    return Get-Process -Id $processId -ErrorAction Stop
}

function Stop-OdysseusServer {
    param(
        [Parameter(Mandatory = $true)]
        [System.Diagnostics.Process]$Process,

        [int]$TimeoutSeconds = 60
    )

    $Process.Refresh()

    if ($Process.HasExited) {
        return $true
    }

    Write-Host "Sending CTRL_BREAK_EVENT to Odysseus process group..."

    $sent = [Odysseus.NativeProcess]::SendBreak($Process.Id)

    if (-not $sent) {
        Write-Warning "Could not send CTRL_BREAK_EVENT."
        return $false
    }

    if ($Process.WaitForExit($TimeoutSeconds * 1000)) {
        Write-Host "Odysseus server process exited."
        return $true
    }

    Write-Warning (
        "Odysseus did not exit within {0} seconds. " +
        "No forced termination was performed."
    ) -f $TimeoutSeconds

    return $false
}

Export-ModuleMember -Function `
    Start-OdysseusServer, `
    Stop-OdysseusServer
