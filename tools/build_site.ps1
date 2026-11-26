<#
.SYNOPSIS
  Assembles the deployable site (A9.2): static home page + the Flutter app.

.DESCRIPTION
  1. flutter build web --release  (app/build/web)
  2. site/  = the Flutter build; its index.html is renamed app.html
  3. landing/* is copied on top (the static home page becomes /index.html;
     robots.txt, sitemap.xml, _redirects, _headers, fonts, icons, og-image)
  4. tools/check_site.py checks the result.

  Without -Production the check only WARNS about leftovers (placeholders, the
  PLACEHOLDER:* markers of the hero / share image / icons / footer links, the
  TASLAK banner, [ALAN ADI]). With -Production every one of them, and a
  missing -SiteUrl, is an ERROR and the build fails (exit code 1).

  -AnalyticsToken adds the Cloudflare Web Analytics beacon to the STATIC pages
  only (never app.html); without it no script is added (and -Production only
  warns). The token is passed to tools/inject_analytics.py through the
  environment and is not printed.

  Nothing is deployed. Dart defines (Supabase address, keys, map style, ...)
  come from -DefineFile (a --dart-define-from-file JSON, e.g. the PRODUCTION
  file; never commit it).

.EXAMPLE
  tools\build_site.ps1                                   # dev preview build
  tools\build_site.ps1 -Production -SiteUrl https://histoguessr.example -DefineFile app\config\prod.local.json
#>
[CmdletBinding()]
param(
  [switch]$Production,
  [string]$SiteUrl,
  [string]$DefineFile,
  [string]$AnalyticsToken,
  [switch]$SkipFlutterBuild
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$app = Join-Path $root 'app'
$landing = Join-Path $root 'landing'
$site = Join-Path $root 'site'

if ($Production -and -not $SiteUrl) {
  Write-Error 'build_site: -Production needs -SiteUrl (the public address).'
  exit 1
}

$python = Join-Path $root '.venv\Scripts\python.exe'
if (-not (Test-Path $python)) { $python = 'python' }

if (-not $SkipFlutterBuild) {
  Push-Location $app
  try {
    $flutterArgs = @('build', 'web', '--release')
    if ($DefineFile) { $flutterArgs += "--dart-define-from-file=$DefineFile" }
    # Flutter writes progress and notices to stderr; only the exit code counts.
    $ErrorActionPreference = 'Continue'
    & flutter @flutterArgs
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed' }
  } finally {
    Pop-Location
  }
}

$build = Join-Path $app 'build\web'
if (-not (Test-Path (Join-Path $build 'index.html'))) {
  Write-Error "build_site: $build has no index.html (run without -SkipFlutterBuild)."
  exit 1
}

if (Test-Path $site) { Remove-Item -Recurse -Force $site }
New-Item -ItemType Directory -Force $site | Out-Null
Copy-Item -Recurse -Force (Join-Path $build '*') $site
Move-Item -Force (Join-Path $site 'index.html') (Join-Path $site 'app.html')
Copy-Item -Recurse -Force (Join-Path $landing '*') $site
# Tests of the static pages are not part of the site.
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue (Join-Path $site 'tests')

if ($AnalyticsToken) {
  $env:CF_ANALYTICS_TOKEN = $AnalyticsToken
  try {
    & $python (Join-Path $PSScriptRoot 'inject_analytics.py') $site
    if ($LASTEXITCODE -ne 0) { Write-Error 'build_site: the analytics beacon step failed.'; exit 1 }
  } finally {
    Remove-Item Env:\CF_ANALYTICS_TOKEN -ErrorAction SilentlyContinue
  }
}

$checkArgs = @((Join-Path $PSScriptRoot 'check_site.py'), $site)
if ($SiteUrl) { $checkArgs += @('--site-url', $SiteUrl) }
if ($Production) { $checkArgs += '--production' }
& $python @checkArgs
if ($LASTEXITCODE -ne 0) {
  Write-Error 'build_site: the site check failed (see ERROR lines above).'
  exit 1
}
Write-Host "Site ready: $site"
