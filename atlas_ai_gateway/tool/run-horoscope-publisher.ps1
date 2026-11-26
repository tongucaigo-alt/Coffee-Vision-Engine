[CmdletBinding()]
param(
    [string]$Config = "$env:LOCALAPPDATA\AtlasAiBeta\gateway.json",
    [string]$NodePath = (Get-Command node -ErrorAction Stop).Source
)

$ErrorActionPreference = 'Stop'
$env:ATLAS_AI_CONFIG = [IO.Path]::GetFullPath($Config)
$log = Join-Path (Split-Path -Parent $env:ATLAS_AI_CONFIG) 'horoscope-publisher.log'
$publisher = Join-Path $PSScriptRoot 'publish-horoscopes.mjs'

# Use Istanbul's day even when the local scheduler catches up after a reboot.
$timeZone = [TimeZoneInfo]::FindSystemTimeZoneById('Turkey Standard Time')
$istanbul = [TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $timeZone)
if ($istanbul.TimeOfDay -lt [TimeSpan]::FromMinutes(1)) {
    exit 0
}

& $NodePath $publisher --generate 2>&1 | ForEach-Object {
    $line = "$_"
    Add-Content -LiteralPath $log -Value $line -Encoding UTF8
    Write-Output $line
}
exit $LASTEXITCODE

