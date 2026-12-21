$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$dir=Join-Path $PSScriptRoot ('fixture-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $dir | Out-Null
try {
    $exe=Join-Path $repo 'artifacts\KeyHarbor-Setup.exe'
    $asm=[Reflection.Assembly]::LoadFrom($exe)
    $stream=$asm.GetManifestResourceStream('KeyHarborPayload.zip')
    $file=[IO.File]::Create((Join-Path $dir 'payload.zip'))
    try {$stream.CopyTo($file)} finally {$file.Dispose(); $stream.Dispose()}
    $s=Get-Content (Join-Path $repo 'packaging\Setup.cs') -Raw
    $root=Join-Path $dir 'Programs\KeyHarbor'
    $menu=Join-Path $dir 'Key Harbor Menu.lnk'
    $desktop=Join-Path $dir 'Key Harbor.lnk'
    $s=[regex]::Replace($s,'static readonly string Root = .*?;',('static readonly string Root = @"'+$root+'";'))
    $s=[regex]::Replace($s,'static readonly string Menu = .*?;',('static readonly string Menu = @"'+$menu+'";'))
    $s=[regex]::Replace($s,'return Path.Combine\(Environment.GetFolderPath\(Environment.SpecialFolder.DesktopDirectory\), "Key Harbor.lnk"\);',('return @"'+$desktop+'";'))
    $a=$s.IndexOf('    static void Register()')
    $b=$s.IndexOf('    static void Install(', $a)
    $s=$s.Substring(0,$a)+'    static void Register() {}'+[Environment]::NewLine+$s.Substring($b)
    $test=@'
            if (args.Length > 0 && args[0] == "--fixture") {
                Install(false, true);
                if (File.Exists(DesktopLink())) return 10;
                Shortcut(true);
                if (!File.Exists(DesktopLink())) return 11;
                Install(false, true);
                if (!File.Exists(DesktopLink()) || !String.Equals(ShortcutTarget(DesktopLink()), Path.Combine(Root, "KeyHarbor.exe"), StringComparison.OrdinalIgnoreCase)) return 12;
                File.Delete(DesktopLink());
                Install(false, true);
                if (File.Exists(DesktopLink())) return 13;
                return 0;
            }
'@
    $s=$s.Replace('            if (args.Length > 0 && args[0] == "--verify")', $test+[Environment]::NewLine+'            if (args.Length > 0 && args[0] == "--verify")')
    $cs=Join-Path $dir 'Setup.cs'
    [IO.File]::WriteAllText($cs,$s,[Text.UTF8Encoding]::new($true))
    $csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    $out=Join-Path $dir 'Fixture.exe'
    & $csc /nologo /target:winexe "/out:$out" "/resource:$(Join-Path $dir 'payload.zip'),KeyHarborPayload.zip" /reference:System.Windows.Forms.dll /reference:System.Drawing.dll /reference:System.IO.Compression.dll /reference:System.IO.Compression.FileSystem.dll $cs
    if ($LASTEXITCODE -ne 0) {throw 'Fixture compilation failed'}
    $p=Start-Process $out -ArgumentList '--fixture' -Wait -PassThru -WindowStyle Hidden
    if ($p.ExitCode -ne 0) {throw "Fixture failed $($p.ExitCode)"}
    'Isolated install, reinstall and desktop shortcut tests passed'
} finally {
    $resolved=(Resolve-Path -LiteralPath $dir).Path
    if ($resolved.StartsWith($PSScriptRoot+[IO.Path]::DirectorySeparatorChar) -and (Split-Path $resolved -Leaf) -match '^fixture-[0-9a-f]{32}$') {Remove-Item -LiteralPath $resolved -Recurse -Force}
}
