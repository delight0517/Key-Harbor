param([Parameter(Mandatory=$true)][string]$AutoHotkeyExe)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('KeyHarborMcpTest-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $scratch | Out-Null
$app = $null; $server = $null
try {
    $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    $exe = Join-Path $scratch 'KeyHarborMcp.exe'
    & $csc /nologo /codepage:65001 /target:exe /platform:x64 /reference:System.Web.Extensions.dll "/out:$exe" (Join-Path $root 'mcp\KeyHarborMcp.cs')
    if ($LASTEXITCODE) { throw 'MCP compilation failed' }
    $appInfo = New-Object Diagnostics.ProcessStartInfo
    $appInfo.FileName = $AutoHotkeyExe
    $appInfo.Arguments = '/ErrorStdOut "' + (Join-Path $root 'app\Mapper.ahk') + '" --agent-test'
    $appInfo.UseShellExecute = $false
    $appInfo.CreateNoWindow = $true
    $appInfo.EnvironmentVariables['LOCALAPPDATA'] = $scratch
    $appInfo.EnvironmentVariables['KEYHARBOR_TEST_MODE'] = '1'
    $app = [Diagnostics.Process]::Start($appInfo)
    $heartbeat = Join-Path $scratch 'KeyHarbor\AgentBridge\heartbeat'
    for ($i=0; $i -lt 100 -and !(Test-Path $heartbeat) -and !$app.HasExited; $i++) { Start-Sleep -Milliseconds 100 }
    if (!(Test-Path $heartbeat)) { throw 'Test app did not start its bridge' }
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $exe; $info.UseShellExecute = $false
    $info.RedirectStandardInput = $true; $info.RedirectStandardOutput = $true
    $info.EnvironmentVariables['LOCALAPPDATA'] = $scratch
    $server = [Diagnostics.Process]::Start($info)
    function Invoke-McpTestRequest($Id, $Method, $Parameters) {
        $line = @{jsonrpc='2.0'; id=$Id; method=$Method; params=$Parameters} | ConvertTo-Json -Compress -Depth 12
        $server.StandardInput.WriteLine($line); $server.StandardInput.Flush()
        $task = $server.StandardOutput.ReadLineAsync()
        if (!$task.Wait(25000)) { throw 'MCP response timed out' }
        $response = $task.Result | ConvertFrom-Json
        if ($response.error) { throw $response.error.message }
        return $response.result
    }
    function Invoke-McpTestTool($Id, $Name, $Arguments) {
        $r = Invoke-McpTestRequest $Id 'tools/call' @{name=$Name; arguments=$Arguments}
        if ($r.isError) { throw "$Name failed: $($r.content[0].text)" }
        return ($r.content[0].text | ConvertFrom-Json)
    }
    $init = Invoke-McpTestRequest 1 'initialize' @{protocolVersion='2025-06-18'}
    if ($init.serverInfo.name -ne 'key-harbor') { throw 'Invalid initialization' }
    $list = Invoke-McpTestRequest 2 'tools/list' @{}
    if ($list.tools.Count -lt 10) { throw 'Missing tools' }
    $created = Invoke-McpTestTool 3 'profile_create' @{name='MCP test';user='Test'}
    $profile = $created.'Result.Profile'
    if (!$profile) { throw 'No profile ID' }
    $null = Invoke-McpTestTool 4 'mapping_set' @{profile=$profile;source='LeftCtrl';action='disable'}
    $null = Invoke-McpTestTool 5 'mapping_set' @{profile=$profile;source='CapsLock';action='RightAlt'}
    $rules = Invoke-McpTestTool 6 'profile_get' @{profile=$profile}
    if ($rules.'Rules.1D' -ne 'BLOCK' -or $rules.'Rules.3A' -ne '138') { throw 'Rule round trip failed' }
    $null = Invoke-McpTestTool 7 'mapping_remove' @{profile=$profile;source='LeftCtrl'}
    $null = Invoke-McpTestTool 8 'mouse_set' @{vertical=$true;horizontal=$false}
    $status = Invoke-McpTestTool 9 'status' @{}
    if ($status.'Result.Vertical' -ne 'true') { throw 'Mouse setting failed' }
    $bad = Invoke-McpTestRequest 10 'tools/call' @{name='mapping_set';arguments=@{source='NotAKey';action='disable'}}
    if (!$bad.isError) { throw 'Invalid key accepted' }
    Write-Output 'MCP initialization, tools, profile, mapping, mouse and validation tests passed.'
} finally {
    if ($server -and !$server.HasExited) { $server.Kill(); $server.WaitForExit() }
    if ($app -and !$app.HasExited) { $app.Kill(); $app.WaitForExit() }
    $resolved = (Resolve-Path -LiteralPath $scratch).Path
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if ($resolved.StartsWith($tempRoot,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path $resolved -Leaf) -match '^KeyHarborMcpTest-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
