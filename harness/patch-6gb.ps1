<#
.SYNOPSIS
  Applies the 6 GB / 16 GB edition edits to a fork's source tree.

.DESCRIPTION
  The memory limits this launcher used to pass as environment variables are not
  in the binary: the launcher cannot prove a fork reads a switch, and a stale
  value (for example VICTORY_TEXTURE_BUDGET_MB=768 from an older profile) starves
  the texture cache no matter what the card can hold.

  This script edits the source instead. Every edit in
  build\6gb\<target>\edits.json has an exact anchor (a snippet that must occur
  exactly once), the reason it exists, and a marker that says the edit is
  already in place. A file that does not match is reported as a failure and the
  script exits non-zero: it never guesses.

  Nothing is downloaded here; build-6gb.ps1 fetches the source and calls this.

.PARAMETER Source
  Root of an extracted source tree (the folder holding Cargo.toml).

.PARAMETER Target
  Which patch table: `nvidia` (VIctory-NVIDIA, the default) or `ccs03`. See
  build\6gb\targets.json.

.PARAMETER Measured
  Also apply the `measured` group: settings another low-VRAM fork measured on
  4 GB / 16 GB hardware that our source can honour (see
  build\6gb\nvidia\PORTED_FROM_RTX3050.md).

.PARAMETER LevelsOnDemand
  Also apply the experimental "levels given memory on demand" group.

.PARAMETER Lto
  Also apply the release-profile group (thin LTO, one codegen unit).

.PARAMETER Check
  Report what would be done (and whether every edit matches) without writing.

.EXAMPLE
  .\patch-6gb.ps1 -Source setup\nvidia-6gb\src -Check

.EXAMPLE
  .\patch-6gb.ps1 -Source setup\ccs03-6gb\src -Target ccs03 -Check
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$Source,
  [string]$Target = 'nvidia',
  [string]$EditsPath,
  [string]$NewFiles,
  [switch]$Measured,
  [switch]$LevelsOnDemand,
  [switch]$Lto,
  [switch]$Check
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$targetDir = Join-Path $repoRoot ('build\6gb\' + $Target)
if (-not $EditsPath) { $EditsPath = Join-Path $targetDir 'edits.json' }
if (-not $NewFiles) { $NewFiles = Join-Path $targetDir 'new-files' }

if (-not (Test-Path (Join-Path $Source 'Cargo.toml'))) {
  throw "Not a VIctory source tree (no Cargo.toml): $Source"
}
if (-not (Test-Path $EditsPath)) { throw "Missing patch table: $EditsPath" }

$groups = @('core')
if ($Measured) { $groups += 'measured' }
if ($LevelsOnDemand) { $groups += 'levels' }
if ($Lto) { $groups += 'lto' }

# Read as UTF-8 explicitly: Windows PowerShell 5.1's Get-Content -Raw would
# decode a UTF-8 file without a BOM as ANSI and mangle the anchors.
$edits = @(([System.IO.File]::ReadAllText($EditsPath, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json)
if ($edits.Count -eq 0) { throw "Patch table is empty: $EditsPath" }

function Read-Utf8([string]$path) {
  return [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
}
function Write-Utf8([string]$path, [string]$text) {
  $enc = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($path, $text, $enc)
}
function First-Line([string]$text) {
  $i = $text.IndexOf("`n")
  if ($i -lt 0) { return $text.Trim() }
  return $text.Substring(0, $i).Trim()
}

Write-Host ''
Write-Host "6 GB edition patches -> $Source" -ForegroundColor Cyan
Write-Host "  target: $Target" -ForegroundColor DarkGray
Write-Host "  table: $EditsPath" -ForegroundColor DarkGray
Write-Host "  groups: $($groups -join ', ')" -ForegroundColor DarkGray
if ($Check) { Write-Host '  CHECK ONLY - nothing is written' -ForegroundColor Yellow }
Write-Host ''

$applied = 0
$already = 0
$skipped = 0
$failed = @()
$touched = @{}

foreach ($e in $edits) {
  $group = [string]$e.group
  if ($groups -notcontains $group) { $skipped++; continue }

  $rel = [string]$e.file
  $find = [string]$e.find
  $replace = [string]$e.replace
  $why = [string]$e.why
  $marker = [string]$e.marker

  $path = Join-Path $Source $rel
  if (-not (Test-Path $path)) {
    $failed += "MISSING FILE  $rel  -  $why"
    continue
  }

  $text = Read-Utf8 $path
  $normalised = $false
  if ($text.Contains("`r`n")) {
    # A checkout with CRLF line endings: match on LF, write LF.
    $text = $text.Replace("`r`n", "`n")
    $normalised = $true
  }

  # The marker first: some anchors are part of their own replacement (an
  # insertion after a block), so "the anchor is still there" does not mean the
  # edit is missing. Applied twice would duplicate the insertion.
  if ($marker -and $text.IndexOf($marker, [System.StringComparison]::Ordinal) -ge 0) {
    Write-Host ("  [{0,-6}] {1}  already applied" -f $group, $rel) -ForegroundColor DarkGray
    $already++
    continue
  }

  $first = $text.IndexOf($find, [System.StringComparison]::Ordinal)
  if ($first -lt 0) {
    $failed += "NO ANCHOR     $rel  -  $why`n                expected: $(First-Line $find)"
    continue
  }

  $second = $text.IndexOf($find, $first + 1, [System.StringComparison]::Ordinal)
  if ($second -ge 0) {
    $failed += "AMBIGUOUS     $rel  -  the anchor occurs more than once: $(First-Line $find)"
    continue
  }

  if (-not $Check) {
    $patched = $text.Substring(0, $first) + $replace + $text.Substring($first + $find.Length)
    Write-Utf8 $path $patched
  }
  if ($normalised) { Write-Host ("  [{0,-6}] {1}  (line endings normalised to LF)" -f $group, $rel) -ForegroundColor DarkYellow }
  else { Write-Host ("  [{0,-6}] {1}" -f $group, $rel) -ForegroundColor Green }
  $applied++
  if (-not $Check) { $touched[$rel] = $true }
}

# New files the edits refer to (the budget module itself).
if (Test-Path $NewFiles) {
  Get-ChildItem -Path $NewFiles -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($NewFiles.Length).TrimStart('\', '/')
    $dest = Join-Path $Source $rel
    $same = (Test-Path $dest) -and ((Get-FileHash $dest -Algorithm SHA256).Hash -eq (Get-FileHash $_.FullName -Algorithm SHA256).Hash)
    if ($same) {
      Write-Host ("  [new   ] {0}  already applied" -f $rel) -ForegroundColor DarkGray
      $already++
    } elseif (-not $Check) {
      $dir = Split-Path -Parent $dest
      if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
      Copy-Item -Path $_.FullName -Destination $dest -Force
      Write-Host ("  [new   ] {0}" -f $rel) -ForegroundColor Green
      $applied++
      $touched[$rel] = $true
    } else {
      Write-Host ("  [new   ] {0}  would be written" -f $rel) -ForegroundColor Green
      $applied++
    }
  }
}

Write-Host ''
if ($failed.Count -gt 0) {
  Write-Host "FAILED: $($failed.Count) edit(s) did not match this source revision." -ForegroundColor Red
  foreach ($f in $failed) { Write-Host "  $f" -ForegroundColor Red }
  Write-Host ''
  Write-Host '  The source is a different revision than the patch table was written for.'
  Write-Host '  Nothing was guessed and no partial edit was applied to those files.'
  Write-Host ('  Re-check build\6gb\' + $Target + '\edits.json against the new source before building.')
  exit 1
}

$verb = 'applied'
if ($Check) { $verb = 'would apply' }
Write-Host "OK: $applied $verb, $already already in place, $skipped skipped by group." -ForegroundColor Green
if ($touched.Count -gt 0) {
  Write-Host '  files changed:' -ForegroundColor DarkGray
  foreach ($f in ($touched.Keys | Sort-Object)) { Write-Host "    $f" -ForegroundColor DarkGray }
}
Write-Host ''
exit 0
