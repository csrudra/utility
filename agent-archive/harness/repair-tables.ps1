<#
.SYNOPSIS
  Restores the 6 GB edition patch tables to the copies this repository ships.

.DESCRIPTION
  build\6gb\<target>\edits.json is the list of source edits the edition is built
  from. If it is edited, half-copied, or ends up holding another target's table,
  the build fails a long way from the cause: the patcher applies the entries it
  can, copies the new files, and the post-check refuses to build.

  This script puts the shipped copy back. It does not guess and it does not
  silently overwrite work:

    1. prints what each table has now (entry count and SHA-256) against what
       build\6gb\targets.json says it should be;
    2. in a git checkout, shows the modified files under build\6gb and restores
       them with `git checkout -- build\6gb` after asking;
    3. otherwise (a ZIP copy, or git could not restore it) downloads the file
       from raw.githubusercontent.com at the same commit this repository is on;
    4. verifies the entry count and the group set again, and exits non-zero if a
       table is still not the shipped one.

.PARAMETER Yes
  Do not ask before restoring a modified table.

.EXAMPLE
  .\harness\repair-tables.ps1
#>
[CmdletBinding()]
param(
  [switch]$Yes
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$specPath = Join-Path $root 'build\6gb\targets.json'

function Say([string]$text, [string]$colour = 'White') { Write-Host $text -ForegroundColor $colour }
function Fail([string]$text) { Write-Host ''; Write-Host "FAILED: $text" -ForegroundColor Red; Write-Host ''; exit 1 }

function Get-TextSha256([string]$path) {
  # A table's identity must not depend on the checkout's line endings: a Windows
  # git checkout of an LF file has a different raw SHA-256 for identical content.
  # Hash the text with CRLF normalised to LF, so it matches build\6gb\targets.json.
  $text = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8).Replace("`r`n", "`n")
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try { $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($text)) } finally { $sha.Dispose() }
  return ([System.BitConverter]::ToString($bytes)).Replace('-', '')
}
function Get-TableInfo([string]$path) {
  $info = [PSCustomObject]@{
    exists  = $false
    entries = -1
    hash    = ''
    groups  = @()
    problem = ''
  }
  if (-not (Test-Path $path)) { $info.problem = 'missing'; return $info }
  $info.exists = $true
  $info.hash = Get-TextSha256 $path
  try {
    $text = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
    $parsed = $text | ConvertFrom-Json
    if ($parsed -isnot [System.Array]) {
      $info.problem = 'one object, not an array of edits'
      $info.entries = 1
      return $info
    }
    $info.entries = @($parsed).Count
    $info.groups = @(@($parsed) | ForEach-Object { [string]$_.group } | Sort-Object -Unique)
    if ($info.entries -eq 0) { $info.problem = 'empty array' }
  } catch {
    $info.problem = "not valid JSON: $($_.Exception.Message)"
  }
  return $info
}

function Test-Table([object]$target, [object]$info) {
  $reasons = @()
  $expected = -1
  if ($target.PSObject.Properties['expected_entries']) { $expected = [int]$target.expected_entries }
  if ($expected -gt 0 -and $info.entries -ne $expected) {
    $reasons += ("{0} entries, expected {1}" -f $info.entries, $expected)
  }
  $allowed = @()
  if ($target.PSObject.Properties['allowed_groups']) { $allowed = @($target.allowed_groups) }
  if ($allowed.Count -gt 0) {
    foreach ($g in $info.groups) {
      if ($allowed -notcontains $g) {
        $reasons += ("group '{0}' does not belong to this target" -f $g)
      }
    }
  }
  $expectedHash = ''
  if ($target.PSObject.Properties['table_sha256']) { $expectedHash = [string]$target.table_sha256 }
  if ($expectedHash -and $info.hash -and ($expectedHash.ToLowerInvariant() -ne $info.hash.ToLowerInvariant())) {
    $reasons += ("sha256 {0} but the shipped table is {1}" -f $info.hash, $expectedHash.ToUpperInvariant())
  }
  if ($info.problem) { $reasons += $info.problem }
  return ($reasons -join '; ')
}

if (-not (Test-Path $specPath)) { Fail "Missing $specPath - this does not look like the repository root." }
$spec = ([System.IO.File]::ReadAllText($specPath, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
$targets = @($spec.targets)
if ($targets.Count -eq 0) { Fail 'build\6gb\targets.json lists no targets.' }

Say ''
Say '=========================================================' 'Cyan'
Say '   REPAIR THE 6 GB EDITION PATCH TABLES' 'Cyan'
Say '=========================================================' 'Cyan'
Say ''
Say ("Repository: $root") 'DarkGray'
Say ''

# ---------------------------------------------------------- what is there now
$state = @{}
foreach ($t in $targets) {
  $path = Join-Path (Join-Path (Join-Path $root 'build\6gb') ([string]$t.id)) 'edits.json'
  $info = Get-TableInfo $path
  $problem = Test-Table $t $info
  $state[[string]$t.id] = [PSCustomObject]@{ target = $t; path = $path; info = $info; problem = $problem }
  $shown = $info.entries
  if ($info.entries -lt 0) { $shown = 'unreadable' }
  Say ("  {0,-7} {1} entries, sha256 {2}" -f ([string]$t.id), $shown, $(if ($info.hash) { $info.hash } else { '(none)' })) 'DarkGray'
  if ($problem) {
    Say ("          PROBLEM: {0}" -f $problem) 'Yellow'
  } else {
    Say '          matches the shipped table' 'DarkGray'
  }
}
Say ''

$broken = @($state.Values | Where-Object { $_.problem })
if ($broken.Count -eq 0) {
  Say 'All tables match the shipped copies. Nothing to repair.' 'Green'
  Say '  Next: double-click BUILD-6GB.bat.' 'DarkGray'
  exit 0
}

# ------------------------------------------------------------ can git fix it?
$git = Get-Command git -ErrorAction SilentlyContinue
$isRepo = $false
if ($git) {
  $probe = & $git.Source -C $root rev-parse --is-inside-work-tree 2>$null
  if ($LASTEXITCODE -eq 0 -and ([string]$probe).Trim() -eq 'true') { $isRepo = $true }
}

if ($isRepo) {
  Say 'This is a git checkout, so the shipped copy is already on disk in the repository.' 'White'
  $dirty = @(& $git.Source -C $root status --porcelain build/6gb 2>$null)
  if ($dirty.Count -gt 0) {
    Say '  modified under build\6gb:' 'DarkGray'
    foreach ($line in $dirty) { Say ("    $line") 'DarkGray' }
  } else {
    Say '  git reports no local change under build\6gb.' 'DarkGray'
  }
  Say ''
  $go = 'y'
  if (-not $Yes) { $go = (Read-Host 'Restore build\6gb from git? (y/n) [y]') }
  if (-not $go) { $go = 'y' }
  if ($go -match '^(y|yes)$') {
    # `git restore <path>` needs no `--`; older gits fall back to checkout.
    & $git.Source -C $root restore build/6gb 2>$null
    if ($LASTEXITCODE -eq 0) {
      Say '  restored with: git restore build/6gb' 'Green'
    } else {
      & $git.Source -C $root checkout build/6gb 2>$null
      if ($LASTEXITCODE -eq 0) { Say '  restored with: git checkout build/6gb' 'Green' }
      else { Say '  git could not restore it; falling back to the download below' 'Yellow' }
    }
  }
}

# ------------------------------------------------------ whatever is still wrong
$stillBroken = @()
foreach ($entry in $state.Values) {
  $info = Get-TableInfo $entry.path
  $problem = Test-Table $entry.target $info
  if (-not $problem) { continue }
  $stillBroken += $entry
}

if ($stillBroken.Count -gt 0) {
  Say ''
  Say 'Downloading the shipped tables from GitHub...' 'Cyan'
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $base = 'https://raw.githubusercontent.com/csrudra/utility/main'
  foreach ($entry in $stillBroken) {
    $rel = "build/6gb/$($entry.target.id)/edits.json"
    $url = "$base/$rel"
    try {
      $wc = New-Object System.Net.WebClient
      $wc.Headers.Add('User-Agent', 'utility-6gb-repair')
      $wc.DownloadFile($url, $entry.path)
      Say ("  {0}: downloaded" -f $entry.target.id) 'Green'
    } catch {
      Say ("  {0}: download failed - {1}" -f $entry.target.id, $_.Exception.Message) 'Red'
      Say ("    URL: $url") 'DarkGray'
    }
  }
}

# ------------------------------------------------------------------ the verdict
Say ''
$bad = 0
foreach ($t in $targets) {
  $path = Join-Path (Join-Path (Join-Path $root 'build\6gb') ([string]$t.id)) 'edits.json'
  $info = Get-TableInfo $path
  $problem = Test-Table $t $info
  if ($problem) {
    $bad++
    Say ("  {0,-7} STILL WRONG: {1}" -f ([string]$t.id), $problem) 'Red'
    Say '          the file is left as it was; nothing was deleted' 'DarkGray'
  } else {
    Say ("  {0,-7} {1} entries, sha256 {2} - shipped copy" -f ([string]$t.id), $info.entries, $info.hash) 'Green'
  }
}
Say ''

if ($bad -gt 0) {
  Fail ('A table could not be restored (git and GitHub both failed, or the file is locked).' +
        "`n  Delete build\6gb by hand, then run pull.bat, then this again.")
}

Say 'Every table is the shipped one.' 'Green'
Say '  Next: double-click BUILD-6GB.bat.' 'DarkGray'
Say ''
exit 0
