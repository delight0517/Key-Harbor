param([Parameter(Mandatory=$true)][string]$AutoHotkeyExe)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('KeyHarborStudioTest-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $scratch | Out-Null
$engine = $null
try {
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    $wpf = Join-Path (Split-Path $csc -Parent) 'WPF'
    $studio = Join-Path $scratch 'Studio.exe'
    & $csc /nologo /codepage:65001 /target:winexe "/lib:$wpf" "/out:$studio" /reference:PresentationCore.dll /reference:PresentationFramework.dll /reference:WindowsBase.dll /reference:System.Xaml.dll (Join-Path $root 'packaging\Studio.cs')
    if ($LASTEXITCODE) { throw 'Studio compilation failed' }
    $report = Join-Path $scratch 'studio-test.txt'
    $test = Start-Process $studio -ArgumentList @('--self-test', ('"' + $report + '"')) -PassThru
    if (!$test.WaitForExit(20000)) { $test.Kill(); throw 'Studio self-test timed out' }
    if ($test.ExitCode -or !(Test-Path $report) -or [IO.File]::ReadAllText($report) -ne 'passed') {
        throw "Studio self-test failed: $(if (Test-Path $report) { [IO.File]::ReadAllText($report) })"
    }
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $AutoHotkeyExe
    $info.Arguments = '/ErrorStdOut "' + (Join-Path $root 'app\Mapper.ahk') + '" --agent-test'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.EnvironmentVariables['LOCALAPPDATA'] = $scratch
    $info.EnvironmentVariables['KEYHARBOR_TEST_MODE'] = '1'
    $engine = [Diagnostics.Process]::Start($info)
    $dir = Join-Path $scratch 'KeyHarbor\AgentBridge'
    for ($i=0; $i -lt 200 -and !(Test-Path (Join-Path $dir 'heartbeat')) -and !$engine.HasExited; $i++) { Start-Sleep -Milliseconds 100 }
    if (!(Test-Path (Join-Path $dir 'heartbeat'))) { throw 'Engine bridge did not start' }
    function Invoke-StudioRequest($Operation, $Fields) {
        $id = [guid]::NewGuid().ToString('N')
        $path = Join-Path $dir $id
        $text = "[Request]`r`nOperation=$Operation`r`nExpires=$([DateTime]::UtcNow.AddSeconds(25).ToString('yyyyMMddHHmmss'))`r`n"
        foreach ($key in $Fields.Keys) { $text += "$key=$($Fields[$key])`r`n" }
        [IO.File]::WriteAllText("$path.tmp", $text, [Text.Encoding]::Unicode)
        [IO.File]::Move("$path.tmp", "$path.req")
        for ($i=0; $i -lt 250 -and !(Test-Path "$path.res"); $i++) { Start-Sleep -Milliseconds 100 }
        if (!(Test-Path "$path.res")) { throw "$Operation timed out" }
        $result = [IO.File]::ReadAllText("$path.res")
        if ($result -notmatch 'Status=ok') { throw "$Operation failed" }
        return $result
    }
    $null = Invoke-StudioRequest 'ui_mouse' @{Vertical='1';Horizontal='0';Speed='150'}
    $state = Invoke-StudioRequest 'ui_state' @{}
    if ($state -notmatch 'Vertical=1' -or $state -notmatch 'Speed=150' -or $state -notmatch 'WheelActive=1' -or $state -notmatch '\[Keys\]') { throw 'Mouse state round trip failed' }
    $settings = [IO.File]::ReadAllText((Join-Path $scratch 'KeyHarbor\Settings.ini'))
    if ($settings -notmatch 'ReverseVertical=1' -or $settings -notmatch 'ScrollSpeed=150') { throw 'Mouse settings were not persisted' }
    Write-Output 'Studio rendering and isolated mouse settings tests passed.'
} finally {
    if ($engine -and !$engine.HasExited) { $engine.Kill(); $engine.WaitForExit() }
    $resolved = (Resolve-Path -LiteralPath $scratch).Path
    if ($resolved.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -match '^KeyHarborStudioTest-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
