param(
    [switch]$BuildStore,
    [string]$Identity,
    [string]$Publisher,
    [string]$PublisherDisplayName,
    [string]$MakeAppx,
    [string]$SignTool,
    [string]$SigningThumbprint,
    [string]$TimestampUrl,
    [string]$ReleaseRepo,
    [Parameter(Mandatory=$true)][string]$AutoHotkeyExe
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$out = Join-Path $root 'artifacts'
$build = Join-Path $root ('.build-' + [guid]::NewGuid().ToString('N'))
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (!(Test-Path $csc)) { throw 'The .NET Framework C# compiler is required.' }
if ($ReleaseRepo -and $ReleaseRepo -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { throw 'Invalid release repository.' }
if ($SigningThumbprint -and $SigningThumbprint -notmatch '^[0-9a-fA-F]{40}$') { throw 'Invalid certificate thumbprint.' }
if ($ReleaseRepo -and !$SigningThumbprint) { throw 'Standalone updates require a signing certificate thumbprint.' }
if (($SigningThumbprint -or $BuildStore) -and !$SignTool -and $SigningThumbprint) { throw 'Provide SignTool for signing.' }
if ($BuildStore -and (!$Identity -or !$Publisher -or !$PublisherDisplayName)) {
    throw 'Store packaging requires the Partner Center identity, publisher and display name.'
}
if ($BuildStore -and !$MakeAppx) {
    $sdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
    $MakeAppx = Get-ChildItem $sdk -Filter makeappx.exe -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -eq 'x64' } | Sort-Object FullName -Descending |
        Select-Object -First 1 -ExpandProperty FullName
}
if ($BuildStore -and (!$MakeAppx -or !(Test-Path $MakeAppx))) { throw 'Windows SDK MakeAppx.exe was not found.' }
function Run-Tool([string]$Exe, [string[]]$Arguments) {
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe failed with exit code $LASTEXITCODE" }
}
function Sign-File([string]$Path) {
    if (!$SigningThumbprint) { return }
    $argsList = @('sign','/fd','SHA256','/sha1',$SigningThumbprint)
    if ($TimestampUrl) { $argsList += @('/tr',$TimestampUrl,'/td','SHA256') }
    Run-Tool $SignTool ($argsList + $Path)
}
function Create-Logo([string]$Path, [int]$Size) {
    $bitmap = New-Object System.Drawing.Bitmap $Size, $Size
    $g = [System.Drawing.Graphics]::FromImage($bitmap)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.ColorTranslator]::FromHtml('#172B4D'))
    $brush = New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml('#65D5B9'))
    $scale = $Size / 100.0
    foreach ($r in @(@(23,23,13,54),@(64,23,13,54),@(35,44,30,12))) {
        $g.FillRectangle($brush, [single]($r[0]*$scale), [single]($r[1]*$scale), [single]($r[2]*$scale), [single]($r[3]*$scale))
    }
    $brush.Dispose(); $g.Dispose()
    $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png); $bitmap.Dispose()
}
try {
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    New-Item -ItemType Directory -Force $out, $build | Out-Null
    $stage = Join-Path $build 'payload'
    New-Item -ItemType Directory $stage | Out-Null
    Copy-Item (Join-Path $root 'app') (Join-Path $stage 'app') -Recurse
    if (!(Test-Path -LiteralPath $AutoHotkeyExe -PathType Leaf)) { throw 'Provide an AutoHotkey v2 x64 executable.' }
    Copy-Item -LiteralPath $AutoHotkeyExe -Destination (Join-Path $stage 'app\AutoHotkey64.exe')
    Copy-Item (Join-Path $root 'COPYING-AutoHotkey-GPL-2.0.txt') (Join-Path $stage 'app\COPYING-AutoHotkey-GPL-2.0.txt')
    $config = Join-Path $stage 'app\UpdateConfig.ini'
    $configuredRepo = if ($ReleaseRepo) { $ReleaseRepo } else { 'delight0517/Key-Harbor' }
    @('[Release]',"Repo=$configuredRepo","SignerThumbprint=$SigningThumbprint") | Set-Content -Encoding ASCII $config
    $assets = Join-Path $build 'assets'
    New-Item -ItemType Directory $assets | Out-Null
    foreach ($size in @(44,150,50,256)) { Create-Logo (Join-Path $assets "Square$size.png") $size }
    $icon = Join-Path $build 'KeyHarbor.ico'
    $png = [IO.File]::ReadAllBytes((Join-Path $assets 'Square256.png'))
    $writer = New-Object IO.BinaryWriter ([IO.File]::Create($icon))
    try {
        $writer.Write([uint16]0); $writer.Write([uint16]1); $writer.Write([uint16]1)
        $writer.Write([byte]0); $writer.Write([byte]0); $writer.Write([byte]0); $writer.Write([byte]0)
        $writer.Write([uint16]1); $writer.Write([uint16]32); $writer.Write([uint32]$png.Length)
        $writer.Write([uint32]22); $writer.Write([byte[]]$png)
    } finally { $writer.Dispose() }
    $launcher = Join-Path $stage 'KeyHarbor.exe'
    Run-Tool $csc @('/nologo','/codepage:65001','/target:winexe','/platform:x64',"/out:$launcher","/win32icon:$icon",'/reference:System.Windows.Forms.dll',(Join-Path $PSScriptRoot 'Launcher.cs'))
    Sign-File $launcher
    $payload = Join-Path $build 'payload.zip'
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, $payload)
    $setup = Join-Path $out 'KeyHarbor-Setup.exe'
    Run-Tool $csc @('/nologo','/codepage:65001','/target:winexe','/platform:x64',"/out:$setup","/win32icon:$icon","/resource:$payload,KeyHarborPayload.zip",'/reference:System.Windows.Forms.dll','/reference:System.IO.Compression.dll','/reference:System.IO.Compression.FileSystem.dll',(Join-Path $PSScriptRoot 'Setup.cs'))
    Sign-File $setup
    if ($BuildStore) {
        $store = Join-Path $build 'store'
        Copy-Item $stage $store -Recurse
        New-Item -ItemType File (Join-Path $store 'app\StoreMode.flag') | Out-Null
        Remove-Item (Join-Path $store 'app\Update.ps1'), (Join-Path $store 'app\UpdateConfig.ini'), (Join-Path $store 'app\CheckUpdate.ps1')
        $storeAssets = Join-Path $store 'Assets'
        New-Item -ItemType Directory $storeAssets | Out-Null
        Copy-Item (Join-Path $assets 'Square44.png') (Join-Path $storeAssets 'Square44.png')
        Copy-Item (Join-Path $assets 'Square150.png') (Join-Path $storeAssets 'Square150.png')
        Copy-Item (Join-Path $assets 'Square50.png') (Join-Path $storeAssets 'StoreLogo.png')
        [xml]$manifest = Get-Content (Join-Path $PSScriptRoot 'AppxManifest.xml') -Raw
        $manifest.Package.Identity.Name = $Identity
        $manifest.Package.Identity.Publisher = $Publisher
        $manifest.Package.Properties.PublisherDisplayName = $PublisherDisplayName
        $manifest.Save((Join-Path $store 'AppxManifest.xml'))
        $msix = Join-Path $out 'KeyHarbor-x64.msix'
        Run-Tool $MakeAppx @('pack','/d',$store,'/p',$msix,'/o')
        Sign-File $msix
    }
    Write-Output "Artifacts: $out"
} finally {
    if (Test-Path -LiteralPath $build) { Remove-Item -LiteralPath $build -Recurse -Force }
}
