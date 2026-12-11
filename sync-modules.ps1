# Sync local HAR modules into each consumer's oh_modules/@caojun.
# ohpm creates junctions for local file: deps; some security software blocks
# reparse points. This script copies the module source instead.
# Run: powershell -NoProfile -ExecutionPolicy Bypass -File sync-modules.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

function Copy-Module([string]$src, [string]$dst) {
  if (-not (Test-Path -LiteralPath $src)) {
    Write-Host "Missing module dir: $src" -ForegroundColor Red
    return
  }
  if (Test-Path -LiteralPath $dst) {
    Remove-Item -LiteralPath $dst -Recurse -Force -ErrorAction SilentlyContinue
  }
  $parent = Split-Path -Parent $dst
  if (-not (Test-Path -LiteralPath $parent)) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
  }
  robocopy $src $dst /E /NFL /NDL /NJH /NJS /NP /XD oh_modules build .hvigor node_modules .git .idea .preview | Out-Null
}

$player       = Join-Path $root 'PlayerKit/player'
$series       = Join-Path $root 'MovieDb/series'
$theme        = Join-Path $root 'ArkUIWidgets/theme'
$segCommon    = Join-Path $root 'ArkUIWidgets/segmented/common'
$segWidget    = Join-Path $root 'ArkUIWidgets/segmented/widgettheme'
$bottomNav    = Join-Path $root 'ArkUIWidgets/bottom-nav'
$multiProg    = Join-Path $root 'ArkUIWidgets/multi-progress'

# segmented/widgettheme
Copy-Module $theme     (Join-Path $root 'ArkUIWidgets/segmented/widgettheme/oh_modules/@caojun/widgets-theme')
Copy-Module $segCommon (Join-Path $root 'ArkUIWidgets/segmented/widgettheme/oh_modules/@caojun/widgets-segmented-common')

# bottom-nav
Copy-Module $theme     (Join-Path $root 'ArkUIWidgets/bottom-nav/oh_modules/@caojun/widgets-theme')

# player
Copy-Module $theme     (Join-Path $root 'PlayerKit/player/oh_modules/@caojun/widgets-theme')
Copy-Module $segWidget (Join-Path $root 'PlayerKit/player/oh_modules/@caojun/widgets-segmented-widgettheme')
Copy-Module $multiProg (Join-Path $root 'PlayerKit/player/oh_modules/@caojun/widgets-multi-progress')

# traffic
Copy-Module $theme     (Join-Path $root 'WebFilm/traffic/oh_modules/@caojun/widgets-theme')

# app
$appModules = Join-Path $root 'WebFilm/entry/oh_modules/@caojun'
Copy-Module $player    (Join-Path $appModules 'player')
Copy-Module $series    (Join-Path $appModules 'series')
Copy-Module (Join-Path $root 'WebFilm/traffic') (Join-Path $appModules 'traffic')
Copy-Module $theme     (Join-Path $appModules 'widgets-theme')
Copy-Module $segCommon (Join-Path $appModules 'widgets-segmented-common')
Copy-Module $segWidget (Join-Path $appModules 'widgets-segmented-widgettheme')
Copy-Module $bottomNav (Join-Path $appModules 'widgets-bottom-nav')
Copy-Module $multiProg (Join-Path $appModules 'widgets-multi-progress')

Write-Host 'Local modules synced to oh_modules.' -ForegroundColor Green
