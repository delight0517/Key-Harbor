param([Parameter(Mandatory=$true)][string]$SetupExe)
$ErrorActionPreference = 'Stop'
$assembly = [Reflection.Assembly]::LoadFrom((Resolve-Path -LiteralPath $SetupExe).Path)
$type = $assembly.GetType('Setup', $true)
$flags = [Reflection.BindingFlags]'Static,NonPublic'
$owned = $type.GetMethod('IsOwnedDirectory', $flags)
$delete = $type.GetMethod('DeleteOwnedDirectory', $flags)
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('HarborCleanupTest-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $scratch | Out-Null
try {
    $old = Join-Path $scratch 'KeyHarbor.backup-test'
    $other = Join-Path $scratch 'Unrelated'
    New-Item -ItemType Directory $old,$other | Out-Null
    [IO.File]::WriteAllText((Join-Path $old '.keyharbor-install'), 'Key Harbor')
    $oldArgs = [object[]]::new(1)
    $oldArgs[0] = $old.ToString()
    $otherArgs = [object[]]::new(1)
    $otherArgs[0] = $other.ToString()
    if (!$owned.Invoke($null, $oldArgs) -or $owned.Invoke($null, $otherArgs)) { throw 'Ownership check failed' }
    $rejected = $false
    try { $delete.Invoke($null, $otherArgs) } catch { $rejected = $true }
    if (!$rejected -or !(Test-Path -LiteralPath $other)) { throw 'Unmarked directory was not protected' }
    $delete.Invoke($null, $oldArgs)
    if (Test-Path -LiteralPath $old) { throw 'Owned directory was not removed' }
    Write-Output 'Installer cleanup checks passed'
} finally {
    $resolved = (Resolve-Path -LiteralPath $scratch).Path
    if ($resolved.StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()), [StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path $resolved -Leaf) -match '^HarborCleanupTest-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
