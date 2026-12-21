param([Parameter(Mandatory=$true)][string]$AutoHotkeyExe)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if (!(Test-Path -LiteralPath $AutoHotkeyExe -PathType Leaf)) { throw 'AutoHotkey v2 executable required.' }
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('KeyHarborTest-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $scratch | Out-Null
$previous = $env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA = $scratch
    foreach ($mode in @('--self-test','--integration-test','--editor-test','--device-page-test','--mapping-test','--background-test')) {
        Write-Output "Running $mode"
        $output = Join-Path $scratch 'stdout.txt'
        $errors = Join-Path $scratch 'stderr.txt'
        $p = Start-Process -FilePath $AutoHotkeyExe -ArgumentList @('/ErrorStdOut',('"' + (Join-Path $root 'app\Mapper.ahk') + '"'),$mode) -PassThru -RedirectStandardOutput $output -RedirectStandardError $errors
        if (!$p.WaitForExit(30000)) { $p.Kill(); $p.WaitForExit(); throw "$mode timed out." }
        $message = Get-Content $output,$errors -Raw
        Write-Output $message
        if ($p.ExitCode -ne 0 -or $message -notmatch 'passed') { throw "$mode failed (exit $($p.ExitCode))." }
    }
    $p = Start-Process -FilePath $AutoHotkeyExe -ArgumentList @('/ErrorStdOut',('"' + (Join-Path $PSScriptRoot 'ScrollTest.ahk') + '"')) -Wait -PassThru -RedirectStandardOutput $output -RedirectStandardError $errors
    $message = Get-Content $output,$errors -Raw
    Write-Output $message
    if ($p.ExitCode -ne 0 -or $message -notmatch 'passed') { throw "Scroll test failed." }
} finally {
    $env:LOCALAPPDATA = $previous
    $resolved = (Resolve-Path -LiteralPath $scratch).Path
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if ($resolved.StartsWith($tempRoot, [StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -match '^KeyHarborTest-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
