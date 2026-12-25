<#
.SYNOPSIS
  Assembles the deployable site (A9.2): static home page + the Flutter app.

.DESCRIPTION
  1. flutter build web --release --no-web-resources-cdn  (app/build/web;
     CanvasKit is served from our own origin, A10.7)
  2. site/  = the Flutter build; its index.html is renamed app.html
  3. landing/* is copied on top (the static home page becomes /index.html;
     robots.txt, sitemap.xml, 404.html, _redirects, _headers, fonts, icons,
     og-image)
  4. tools/render_headers.py fills the _headers template: the static and app
     Content-Security-Policy, the app's sources taken from -DefineFile
     (SUPABASE_URL, R2_PUBLIC_BASE_URL, MAP_STYLE_URL, SENTRY_DSN host; no key
     is read). -CspReportOnly sends them as Content-Security-Policy-Report-Only
     (preview / beta: violations only appear in the browser console).
  5. tools/check_site.py checks the result.

  Without -Production the check only WARNS about leftovers (placeholders, the
  PLACEHOLDER:* markers of the hero / share image / icons / footer links, the
  TASLAK banner, [ALAN ADI], a missing CSP source). With -Production every one
  of them, and a missing -SiteUrl or -DefineFile, is an ERROR and the build
  fails (exit code 1).

  -Beta (A10.3a, closed beta at pastpin.app) is checked like -Production, except
  that the draft legal pages (their [..] placeholders other than [ALAN ADI], their
  TASLAK banner) only WARN. The domain, the CSP sources and every PLACEHOLDER:*
  marker are still errors (the icons and the share image are real since A12.5). -Beta and
  -Production are exclusive; both need -SiteUrl and -DefineFile, and both first
  run tools/check_prod_config.py on the define file (live project, live keys,
  https, no secret; it prints key names only). A failing check stops the build
  before Flutter runs. See docs/ops/a10_3_canli_kurulum.md.

  -AnalyticsToken adds the Cloudflare Web Analytics beacon to the STATIC pages
  only (never app.html); without it no script is added (and -Production only
  warns). The token is passed to tools/inject_analytics.py through the
  environment and is not printed.

  Nothing is deployed. Dart defines (Supabase address, keys, map style, ...)
  come from -DefineFile (a --dart-define-from-file JSON, e.g. the PRODUCTION
  file; never commit it).

.EXAMPLE
  tools\build_site.ps1 -DefineFile app\config\dev.local.json      # dev preview build
  tools\build_site.ps1 -DefineFile app\config\dev.local.json -CspReportOnly
  tools\build_site.ps1 -Beta -SiteUrl https://pastpin.app -DefineFile app\config\prod.local.json
  tools\build_site.ps1 -Production -SiteUrl https://pastpin.app -DefineFile app\config\prod.local.json
#>
[CmdletBinding()]
param(
  [switch]$Production,
  [switch]$Beta,
  [string]$SiteUrl,
  [string]$DefineFile,
  [string]$AnalyticsToken,
  [switch]$CspReportOnly,
  [switch]$SkipFlutterBuild
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$app = Join-Path $root 'app'
$landing = Join-Path $root 'landing'
$site = Join-Path $root 'site'

if ($Production -and $Beta) {
  Write-Error 'build_site: -Production and -Beta are exclusive.'
  exit 1
}
$live = $Production -or $Beta
$liveName = if ($Production) { '-Production' } else { '-Beta' }
if ($live -and -not $SiteUrl) {
  Write-Error "build_site: $liveName needs -SiteUrl (the public address)."
  exit 1
}
if ($live -and -not $DefineFile) {
  Write-Error "build_site: $liveName needs -DefineFile (the live config; the app CSP sources)."
  exit 1
}
if ($DefineFile) {
  # Flutter resolves --dart-define-from-file against app/; so does this.
  $defineFull = if ([System.IO.Path]::IsPathRooted($DefineFile)) { $DefineFile } else { Join-Path $app $DefineFile }
  if (-not (Test-Path $defineFull)) {
    $defineFull = Join-Path $root $DefineFile
  }
  if (-not (Test-Path $defineFull)) {
    Write-Error "build_site: -DefineFile not found: $DefineFile"
    exit 1
  }
  $defineFull = (Resolve-Path $defineFull).Path
}

$python = Join-Path $root '.venv\Scripts\python.exe'
if (-not (Test-Path $python)) { $python = 'python' }

if ($live) {
  # A10.3a: the live build must use the live project and keys. The check
  # prints key names and rules only, never a value.
  $domain = ([System.Uri]$SiteUrl).Host
  & $python (Join-Path $PSScriptRoot 'check_prod_config.py') $defineFull --domain $domain
  if ($LASTEXITCODE -ne 0) {
    Write-Error 'build_site: the live config check failed (see ERROR lines above).'
    exit 1
  }
}

if (-not $SkipFlutterBuild) {
  Push-Location $app
  try {
    # --no-web-resources-cdn: CanvasKit from ./canvaskit/, not www.gstatic.com.
    $flutterArgs = @('build', 'web', '--release', '--no-web-resources-cdn')
    if ($DefineFile) { $flutterArgs += "--dart-define-from-file=$defineFull" }
    # Flutter writes progress and notices to stderr; only the exit code counts.
    $ErrorActionPreference = 'Continue'
    & flutter @flutterArgs
    $ErrorActionPreference = 'Stop'
    if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed' }
    # On Windows, builds started from "c:\..." and "C:\..." keep two build
    # caches; Flutter's stale-output clean-up then deletes the committed
    # generated localizations (lib/l10n/app_localizations*.dart). Put them back
    # (gen-l10n writes the same files; git shows no change).
    if (-not (Test-Path (Join-Path $app 'lib\l10n\app_localizations.dart'))) {
      $ErrorActionPreference = 'Continue'
      & flutter gen-l10n
      $ErrorActionPreference = 'Stop'
      if ($LASTEXITCODE -ne 0) { throw 'flutter gen-l10n failed' }
    }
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

$headerArgs = @((Join-Path $PSScriptRoot 'render_headers.py'), $site)
if ($DefineFile) { $headerArgs += @('--define-file', $defineFull) }
if ($CspReportOnly) { $headerArgs += '--csp-report-only' }
& $python @headerArgs
if ($LASTEXITCODE -ne 0) { Write-Error 'build_site: rendering _headers failed.'; exit 1 }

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
if ($Beta) { $checkArgs += '--beta' }
& $python @checkArgs
if ($LASTEXITCODE -ne 0) {
  Write-Error 'build_site: the site check failed (see ERROR lines above).'
  exit 1
}
Write-Host "Site ready: $site"
