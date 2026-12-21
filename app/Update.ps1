param(
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')][string]$Repo,
    [Parameter(Mandatory=$true)][string]$Version,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-fA-F]{40}$')][string]$Pin,
    [Parameter(Mandatory=$true)][int]$AppPid,
    [Parameter(Mandatory=$true)][long]$Hwnd,
    [switch]$Quiet
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
function Ask([string]$Text) {
    [System.Windows.Forms.MessageBox]::Show($Text, 'Key Harbor', 'YesNo', 'Information')
}
function Notice([string]$Text) {
    [System.Windows.Forms.MessageBox]::Show($Text, 'Key Harbor') | Out-Null
}
Add-Type 'using System; using System.Runtime.InteropServices; public static class HarborWindow { [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l); }'
$temp = $null
try {
    $release = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent'='KeyHarbor-Updater' } -TimeoutSec 20
    if ($release.tag_name -notmatch '^v?(\d+\.\d+\.\d+)$') { throw 'Invalid release version.' }
    $latest = [version]$Matches[1]
    if ($latest -le [version]$Version) {
        if (!$Quiet) { Notice "최신 버전입니다. $Version" }
        exit 0
    }
    $assets = @($release.assets | Where-Object name -eq 'KeyHarbor-Setup.exe')
    if ($assets.Count -ne 1) { throw 'Installer asset missing.' }
    $uri = [uri]$assets[0].browser_download_url
    if ($uri.Scheme -ne 'https' -or $uri.Host -ne 'github.com' -or
        !$uri.AbsolutePath.StartsWith("/$Repo/releases/download/", [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Invalid download URL.'
    }
    if ((Ask "새 버전 $latest 를 다운로드하고 설치할까요? 저장하지 않은 작업을 먼저 저장하세요.") -ne 'Yes') { exit 0 }
    $temp = Join-Path ([IO.Path]::GetTempPath()) ('KeyHarborUpdate-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory $temp | Out-Null
    $exe = Join-Path $temp 'KeyHarbor-Setup.exe'
    Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $exe -TimeoutSec 120
    $sig = Get-AuthenticodeSignature $exe
    if ($sig.Status -ne 'Valid' -or !$sig.SignerCertificate -or $sig.SignerCertificate.Thumbprint -ne $Pin) {
        throw '설치 프로그램의 서명 또는 발행자 인증서가 일치하지 않습니다.'
    }
    if ((Ask '서명을 확인했습니다. 앱을 닫고 설치할까요?') -ne 'Yes') { exit 0 }
    $process = Get-Process -Id $AppPid -ErrorAction SilentlyContinue
    if ($process) {
        [HarborWindow]::PostMessage([IntPtr]$Hwnd, 0x8051, [IntPtr]$AppPid, [IntPtr]::Zero) | Out-Null
        if (!$process.WaitForExit(60000)) { throw '앱이 종료되지 않아 업데이트를 중단했습니다.' }
    }
    $setup = Start-Process -FilePath $exe -ArgumentList '--update' -Wait -PassThru
    if ($setup.ExitCode -ne 0) { throw "설치가 실패했습니다. 코드 $($setup.ExitCode)" }
} catch {
    if (!$Quiet -or $temp) { Notice $_.Exception.Message }
    exit 1
} finally {
    if ($temp -and (Test-Path -LiteralPath $temp)) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
}
