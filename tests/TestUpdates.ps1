$ErrorActionPreference = 'Stop'
$checker = Join-Path (Split-Path $PSScriptRoot -Parent) 'app\CheckUpdate.ps1'
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('HarborUpdateTest-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $scratch | Out-Null
function Invoke-RestMethod {
    param($Uri, $Headers, $TimeoutSec)
    if ($global:HarborTestScenario -eq 'error') { throw 'Simulated network failure' }
    if ($global:HarborTestScenario -eq 'current') { return @{ tag_name='v0.3.2'; assets=@() } }
    if ($global:HarborTestScenario -eq 'missing') { return @{ tag_name='v0.3.4'; assets=@() } }
    return @{ tag_name='v0.3.4'; assets=@(@{ name='KeyHarbor-Setup.exe' }) }
}
try {
    foreach ($case in @('current','new','missing','error')) {
        $global:HarborTestScenario = $case
        $result = Join-Path $scratch "$case.txt"
        & $checker -Repo 'owner/repo' -Version '0.3.3' -Result $result
        $actual = [IO.File]::ReadAllText($result).Trim()
        $expected = switch ($case) { 'current' { 'current' } 'new' { 'new|0.3.4' } default { 'error' } }
        if ($actual -ne $expected) { throw "$case returned $actual instead of $expected" }
    }
    Write-Output 'Update checks passed'
} finally {
    Remove-Variable HarborTestScenario -Scope Global -ErrorAction SilentlyContinue
    $resolved = (Resolve-Path -LiteralPath $scratch).Path
    if ($resolved.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path $resolved -Leaf) -match '^HarborUpdateTest-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
