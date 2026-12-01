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
$tableText = [System.IO.File]::ReadAllText($EditsPath, [System.Text.Encoding]::UTF8)
$tableHash = Get-TextSha256 $EditsPath

# A table is a JSON array of edit objects. Anything else - one object, an older
# layout with an 'edits' property, a truncated file - is not "one edit": it is
# the wrong file. Stop here and print what was read, so the log says
# "1 entry, expected 16" instead of "1 applied, 1 skipped" and leaving the
# caller to work out the arithmetic.
$knownGroups = @('core', 'measured', 'levels', 'lto')
$tableProblems = @()
$parsed = $null
try { $parsed = $tableText | ConvertFrom-Json }
catch { $tableProblems += "it is not valid JSON: $($_.Exception.Message)" }

$edits = @()
if ($null -eq $parsed) {
  if ($tableProblems.Count -eq 0) { $tableProblems += 'the file is empty' }
} else {
  $edits = @($parsed)
  if ($parsed -isnot [System.Array]) {
    if ($parsed.PSObject -and $parsed.PSObject.Properties['edits']) {
      $tableProblems += "it is one object with an 'edits' property, not a JSON array - that is an older layout, so this file is stale"
    } else {
      $tableProblems += 'it is one object, not a JSON array of edits'
    }
  }
}
$tableCount = $edits.Count
if ($tableCount -eq 0 -and $tableProblems.Count -eq 0) { $tableProblems += 'it contains no edits' }

for ($i = 0; $i -lt $tableCount; $i++) {
  $entry = $edits[$i]
  $where = "entry $($i + 1)"
  $group = ''
  if ($entry.PSObject -and $entry.PSObject.Properties['group']) { $group = [string]$entry.group }
  if (-not $entry.file) { $tableProblems += "$where has no 'file'" }
  if (-not $entry.find) { $tableProblems += "$where has no 'find'" }
  if ($null -eq $entry.replace) { $tableProblems += "$where has no 'replace'" }
  if (-not $group) { $tableProblems += "$where has no 'group'" }
  elseif ($knownGroups -notcontains $group) { $tableProblems += "$where has unknown group '$group' (known: $($knownGroups -join ', '))" }
}
$tableGroups = @($edits | ForEach-Object { [string]$_.group } | Sort-Object -Unique)

# What the target says its table should look like. build\6gb\targets.json is the
# one place that knows: how many entries, which groups this target uses, and the
# SHA-256 of the copy this repository ships. Without this, a table with one entry
# from the other target validates fine and the build fails much later, far from
# the cause.
$targetSpec = $null
$targetsPath = Join-Path $repoRoot 'build\6gb\targets.json'
if (Test-Path $targetsPath) {
  try {
    $spec = ([System.IO.File]::ReadAllText($targetsPath, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
    $targetSpec = @($spec.targets) | Where-Object { $_.id -eq $Target } | Select-Object -First 1
  } catch { $targetSpec = $null }
}
$tableWarnings = @()
if ($targetSpec) {
  $expectedEntries = 0
  if ($targetSpec.PSObject.Properties['expected_entries']) { $expectedEntries = [int]$targetSpec.expected_entries }
  if ($expectedEntries -gt 0 -and $tableCount -ne $expectedEntries) {
    $tableProblems += ("it has {0} entries, but target '{1}' expects {2}" -f $tableCount, $Target, $expectedEntries)
  }
  $allowedGroups = @()
  if ($targetSpec.PSObject.Properties['allowed_groups']) { $allowedGroups = @($targetSpec.allowed_groups) }
  if ($allowedGroups.Count -gt 0) {
    foreach ($tableGroup in $tableGroups) {
      if ($allowedGroups -notcontains $tableGroup) {
        $tableProblems += ("it contains group '{0}', which target '{1}' does not use (allowed: {2}) - so this is another target's table, or it was edited" -f $tableGroup, $Target, ($allowedGroups -join ', '))
      }
    }
  }
  $expectedHash = ''
  if ($targetSpec.PSObject.Properties['table_sha256']) { $expectedHash = [string]$targetSpec.table_sha256 }
  if ($expectedHash -and ($expectedHash.ToLowerInvariant() -ne $tableHash.ToLowerInvariant())) {
    $tableWarnings += ("this table differs from the copy the repository ships (expected sha256 {0})" -f $expectedHash.ToUpperInvariant())
  }
}

function Get-TextSha256([string]$path) {
  # A table's identity must not depend on the checkout's line endings: a Windows
  # git checkout of an LF file has a different raw SHA-256 for identical content.
  # Hash the text with CRLF normalised to LF, so it matches build\6gb\targets.json.
  $text = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8).Replace("`r`n", "`n")
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try { $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($text)) } finally { $sha.Dispose() }
  return ([System.BitConverter]::ToString($bytes)).Replace('-', '')
}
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
Write-Host "         $tableCount entries, sha256(lf) $tableHash" -ForegroundColor DarkGray
Write-Host "  groups: $($groups -join ', ')" -ForegroundColor DarkGray

if ($tableProblems.Count -gt 0) {
  Write-Host ''
  Write-Host 'FAILED: the patch table is not usable, so no source file was touched.' -ForegroundColor Red
  Write-Host "  table  : $EditsPath" -ForegroundColor Red
  Write-Host "  sha256 : $tableHash" -ForegroundColor Red
  Write-Host "  entries: $tableCount" -ForegroundColor Red
  foreach ($problem in $tableProblems) { Write-Host "  - $problem" -ForegroundColor Red }
  Write-Host ''
  Write-Host '  Expected: a JSON array of edit objects, each with group/file/find/replace.' -ForegroundColor Yellow
  Write-Host '' -ForegroundColor Yellow
  Write-Host '  FIX: double-click REPAIR-TABLES.bat, beside this script.' -ForegroundColor Yellow
  Write-Host '  It restores build\6gb from git (or from GitHub when this is a ZIP copy),' -ForegroundColor Yellow
  Write-Host '  then prints the entry count and SHA-256 of each table.' -ForegroundColor Yellow
  Write-Host ''
  exit 2
}

foreach ($asked in $groups) {
  if ($tableGroups -notcontains $asked) {
    # A group the target documents as unnecessary is not a warning: say why.
    $note = $null
    if ($targetSpec -and $targetSpec.PSObject.Properties['group_notes']) {
      $notes = $targetSpec.group_notes
      if ($notes -and $notes.PSObject.Properties[$asked]) { $note = [string]$notes.$asked }
    }
    if ($note) {
      Write-Host ("  note: {0}" -f $note) -ForegroundColor DarkGray
    } else {
      Write-Host ("  note: group '{0}' does not occur in this table (has: {1})" -f $asked, ($tableGroups -join ', ')) -ForegroundColor Yellow
    }
  }
}
foreach ($warning in $tableWarnings) {
  Write-Host ("  note: {0}" -f $warning) -ForegroundColor Yellow
  Write-Host '        this is expected only if you edited the table yourself;' -ForegroundColor DarkGray
  Write-Host '        REPAIR-TABLES.bat, beside this script, restores the shipped copy.' -ForegroundColor DarkGray
}
if ($Check) { Write-Host '  CHECK ONLY - nothing is written' -ForegroundColor Yellow }
Write-Host ''

$applied = 0
$already = 0
$skipped = 0
$newWritten = 0
$newSame = 0
$newList = @()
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
      $newSame++
      $newList += "$rel  (already identical)"
    } elseif (-not $Check) {
      $dir = Split-Path -Parent $dest
      if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
      Copy-Item -Path $_.FullName -Destination $dest -Force
      Write-Host ("  [new   ] {0}" -f $rel) -ForegroundColor Green
      $newWritten++
      $newList += "$rel  (written)"
      $touched[$rel] = $true
    } else {
      Write-Host ("  [new   ] {0}  would be written" -f $rel) -ForegroundColor Green
      $newWritten++
      $newList += "$rel  (would be written)"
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

# Every entry in the table must be accounted for exactly once. If the numbers
# do not add up, something above was skipped without being counted and the run
# is not trustworthy - say so instead of printing an OK line.
$accounted = $applied + $already + $skipped + $failed.Count
if ($accounted -ne $tableCount) {
  $detail = "({0} applied, {1} already in place, {2} skipped by group, {3} failed)" -f $applied, $already, $skipped, $failed.Count
  Write-Host ''
  Write-Host ("FAILED: accounting mismatch - {0} of {1} table entries were accounted for {2}" -f $accounted, $tableCount, $detail) -ForegroundColor Red
  Write-Host '  Nothing from this run is trustworthy; the source tree is left as it was patched.' -ForegroundColor Red
  Write-Host ('  table: {0} (sha256 {1})' -f $EditsPath, $tableHash) -ForegroundColor Red
  Write-Host ''
  exit 3
}

$verb = 'applied'
if ($Check) { $verb = 'would apply' }
Write-Host ("OK: {0} edits in the table - {1} {2}, {3} already in place, {4} skipped by group, {5} failed." -f $tableCount, $applied, $verb, $already, $skipped, $failed.Count) -ForegroundColor Green
if ($newList.Count -gt 0) {
  Write-Host ("  new files: {0} {1}, {2} already identical" -f $newWritten, $(if ($Check) { 'would be written' } else { 'written' }), $newSame) -ForegroundColor DarkGray
  foreach ($f in $newList) { Write-Host "    $f" -ForegroundColor DarkGray }
}
if ($touched.Count -gt 0) {
  Write-Host '  files changed:' -ForegroundColor DarkGray
  foreach ($f in ($touched.Keys | Sort-Object)) { Write-Host "    $f" -ForegroundColor DarkGray }
}
Write-Host ('  table sha256: {0}' -f $tableHash) -ForegroundColor DarkGray
Write-Host ''
exit 0
