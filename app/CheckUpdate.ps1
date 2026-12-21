param(
    [Parameter(Mandatory=$true)][ValidatePattern('^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')][string]$Repo,
    [Parameter(Mandatory=$true)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory=$true)][string]$Result
)
$ErrorActionPreference = 'Stop'
$status = 'error'
try {
    $release = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent'='KeyHarbor-Updater' } -TimeoutSec 15
    if ($release.tag_name -match '^v?(\d+\.\d+\.\d+)$') {
        $latest = [version]$Matches[1]
        if ($latest -le [version]$Version) {
            $status = 'current'
        } elseif (@($release.assets | Where-Object name -eq 'KeyHarbor-Setup.exe').Count -eq 1) {
            $status = "new|$latest"
        }
    }
} catch {
    if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 404) {
        $status = 'current'
    }
}
[IO.File]::WriteAllText("$Result.tmp", $status, [Text.Encoding]::UTF8)
[IO.File]::Move("$Result.tmp", $Result)
