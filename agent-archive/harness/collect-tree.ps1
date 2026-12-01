<#
.SYNOPSIS
  Writes a game folder's structure as metadata: paths, sizes, counts.

.DESCRIPTION
  A helper working on the emulation layer needs to know what the game looks
  like from the outside: how many containers, how big the streaming chunks are,
  which assets live where, how deep the tree goes. It does not need the files.

  This walks the folder and writes:

    game-tree.csv           one row per file: relative path, extension, bytes,
                            and optionally its SHA-256 (-Hash)
    game-tree-summary.md    counts and bytes per extension, size buckets, the
                            biggest files, the top-level folders, containers
    game-tree-summary.json  the same numbers, for a tool to read

  No file content is read (except to hash, and only with -Hash), nothing is
  copied, and the absolute root of the folder is removed from every path.

.PARAMETER Folder
  The game folder. Default: the folder of the executable in config.json.

.PARAMETER OutDir
  Where the three files go. Default: the launcher's exports folder.

.PARAMETER Hash
  Also compute each file's SHA-256. Slow on a big folder, and it reads every
  byte, so use it only when a helper asks for hashes.

.PARAMETER Top
  How many files and folders to list (default 30).

.EXAMPLE
  .\collect-tree.ps1
  .\collect-tree.ps1 -Folder "D:\Games\GTA6" -Hash
#>
[CmdletBinding()]
param(
  [string]$Folder,
  [string]$OutDir,
  [switch]$Hash,
  [int]$Top = 30
)

$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot

function Say([string]$text, [string]$colour = 'White') { Write-Host $text -ForegroundColor $colour }
function Fail([string]$text) { Say ''; Say "FAILED: $text" 'Red'; Say ''; exit 1 }

$cfg = $null
$cfgPath = Join-Path $root 'config.json'
if (Test-Path $cfgPath) {
  try { $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json } catch { $cfg = $null }
}
if (-not $Folder -and $cfg -and $cfg.gameExe) { $Folder = Split-Path -Parent ([string]$cfg.gameExe) }
if (-not $Folder) { Fail 'No game folder. Pass -Folder, or run START.cmd setup first.' }
if (-not (Test-Path $Folder)) { Fail "Not a folder: $Folder" }

$dataDir = if ($cfg -and $cfg.dataDir) { [string]$cfg.dataDir } else { Join-Path $root 'data' }
if (-not $OutDir) { $OutDir = Join-Path $dataDir 'exports' }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$resolved = (Resolve-Path -LiteralPath $Folder).Path
Say ''
Say '=== GAME FOLDER STRUCTURE (metadata only) ===' 'Cyan'
Say "  folder : $resolved"
Say "  output : $OutDir"
if ($Hash) { Say '  hashing: on (every byte is read)' 'Yellow' }
Say ''

# ------------------------------------------------------------------ walk ---
Say 'walking the folder...' 'DarkGray'
$files = @(Get-ChildItem -LiteralPath $resolved -Recurse -File -Force -ErrorAction SilentlyContinue)
$total = $files.Count
if ($total -eq 0) { Fail 'The folder holds no files.' }
Say "  $total files"

$rows = New-Object System.Collections.Generic.List[string]
$rows.Add('relative_path,extension,bytes,sha256')
$byExt = @{}
$byTop = @{}
$byDepth = @{}
$buckets = [ordered]@{ '0-1 KB' = 0; '1-100 KB' = 0; '100 KB-1 MB' = 0; '1-16 MB' = 0; '16-64 MB' = 0; '64-256 MB' = 0; '256 MB-1 GB' = 0; '1 GB+' = 0 }
$bytesOfBucket = [ordered]@{ '0-1 KB' = [long]0; '1-100 KB' = [long]0; '100 KB-1 MB' = [long]0; '1-16 MB' = [long]0; '16-64 MB' = [long]0; '64-256 MB' = [long]0; '256 MB-1 GB' = [long]0; '1 GB+' = [long]0 }
$totalBytes = [long]0
$done = 0

foreach ($file in $files) {
  $rel = $file.FullName.Substring($resolved.Length).TrimStart('\', '/')
  $rel = $rel.Replace('\', '/')
  $ext = if ($file.Extension) { $file.Extension.ToLowerInvariant() } else { '(none)' }
  $size = [long]$file.Length
  $totalBytes += $size
  $sha = ''
  if ($Hash) {
    try { $sha = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant() } catch { $sha = 'error' }
  }
  $rows.Add(('"{0}",{1},{2},{3}' -f $rel.Replace('"', '""'), $ext, $size, $sha))

  if (-not $byExt.ContainsKey($ext)) { $byExt[$ext] = @{ n = 0; bytes = [long]0 } }
  $byExt[$ext].n++
  $byExt[$ext].bytes += $size

  $topName = if ($rel.Contains('/')) { $rel.Split('/')[0] } else { '(root)' }
  if (-not $byTop.ContainsKey($topName)) { $byTop[$topName] = @{ n = 0; bytes = [long]0 } }
  $byTop[$topName].n++
  $byTop[$topName].bytes += $size

  $depth = $rel.Split('/').Count - 1
  if (-not $byDepth.ContainsKey($depth)) { $byDepth[$depth] = 0 }
  $byDepth[$depth]++

  if ($size -lt 1024) { $buckets['0-1 KB']++; $bytesOfBucket['0-1 KB'] += $size }
  elseif ($size -lt 102400) { $buckets['1-100 KB']++; $bytesOfBucket['1-100 KB'] += $size }
  elseif ($size -lt 1048576) { $buckets['100 KB-1 MB']++; $bytesOfBucket['100 KB-1 MB'] += $size }
  elseif ($size -lt 16777216) { $buckets['1-16 MB']++; $bytesOfBucket['1-16 MB'] += $size }
  elseif ($size -lt 67108864) { $buckets['16-64 MB']++; $bytesOfBucket['16-64 MB'] += $size }
  elseif ($size -lt 268435456) { $buckets['64-256 MB']++; $bytesOfBucket['64-256 MB'] += $size }
  elseif ($size -lt 1073741824) { $buckets['256 MB-1 GB']++; $bytesOfBucket['256 MB-1 GB'] += $size }
  else { $buckets['1 GB+']++; $bytesOfBucket['1 GB+'] += $size }

  $done++
  if ($done % 5000 -eq 0) { Say ("  {0} of {1}..." -f $done, $total) 'DarkGray' }
}

$csvPath = Join-Path $OutDir 'game-tree.csv'
$rows | Set-Content -LiteralPath $csvPath -Encoding UTF8
Say "  wrote game-tree.csv ($([math]::Round((Get-Item -LiteralPath $csvPath).Length / 1024, 0)) KB)" 'DarkGray'

# ---------------------------------------------------------------- summary ---
$biggest = $files | Sort-Object Length -Descending | Select-Object -First $Top
$extList = $byExt.GetEnumerator() | Sort-Object { $_.Value.bytes } -Descending
$topList = $byTop.GetEnumerator() | Sort-Object { $_.Value.bytes } -Descending
$containers = @('.pkg', '.pak', '.big', '.dat', '.bundle', '.archive', '.arc', '.assets', '.bnd', '.fsb', '.sbk', '.wad', '.pak0', '.idx', '.bin')

$md = New-Object System.Collections.Generic.List[string]
$md.Add('# Game folder structure')
$md.Add('')
$md.Add(("clipped_at      {0}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')))
$md.Add(("files           {0}" -f $total))
$md.Add(("bytes           {0} ({1} GB)" -f $totalBytes, [math]::Round($totalBytes / 1073741824, 2)))
$md.Add(("hashed          {0}" -f ([bool]$Hash)))
$md.Add('')
$md.Add('No file content is in here: paths, sizes and (optionally) hashes only.')
$md.Add('')
$md.Add('## Bytes per extension')
$md.Add('')
$md.Add('| extension | files | bytes | share |')
$md.Add('|---|---|---|---|')
foreach ($entry in $extList) {
  $share = if ($totalBytes -gt 0) { [math]::Round(100 * $entry.Value.bytes / $totalBytes, 1) } else { 0 }
  $md.Add(("| {0} | {1} | {2} | {3}% |" -f $entry.Key, $entry.Value.n, $entry.Value.bytes, $share))
}
$md.Add('')
$md.Add('## Size buckets')
$md.Add('')
$md.Add('| bucket | files | bytes |')
$md.Add('|---|---|---|')
foreach ($key in $buckets.Keys) { $md.Add(("| {0} | {1} | {2} |" -f $key, $buckets[$key], $bytesOfBucket[$key])) }
$md.Add('')
$md.Add(("## The {0} biggest files" -f $Top))
$md.Add('')
foreach ($file in $biggest) {
  $rel = $file.FullName.Substring($resolved.Length).TrimStart('\', '/').Replace('\', '/')
  $md.Add(("| {0} | {1} |" -f [math]::Round($file.Length / 1048576, 2), $rel))
}
$md.Add('')
$md.Add('## Top-level folders')
$md.Add('')
$md.Add('| folder | files | bytes |')
$md.Add('|---|---|---|')
foreach ($entry in $topList) { $md.Add(("| {0} | {1} | {2} |" -f $entry.Key, $entry.Value.n, $entry.Value.bytes)) }
$md.Add('')
$md.Add('## Depth (files at each level below the root)')
$md.Add('')
foreach ($key in ($byDepth.Keys | Sort-Object)) { $md.Add(("- depth {0}: {1} files" -f $key, $byDepth[$key])) }
$md.Add('')
$md.Add('## Container-looking files (by extension)')
$md.Add('')
$found = $false
foreach ($entry in $extList) {
  if ($containers -contains $entry.Key) {
    $found = $true
    $md.Add(("- {0}: {1} files, {2} bytes" -f $entry.Key, $entry.Value.n, $entry.Value.bytes))
  }
}
if (-not $found) { $md.Add('_None by that list of extensions. The biggest files above are the likely containers._') }

$mdPath = Join-Path $OutDir 'game-tree-summary.md'
$md | Set-Content -LiteralPath $mdPath -Encoding UTF8

$json = [ordered]@{
  clipped_at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')
  files = $total
  bytes = $totalBytes
  hashed = [bool]$Hash
  extensions = @($extList | ForEach-Object { [ordered]@{ ext = $_.Key; files = $_.Value.n; bytes = $_.Value.bytes } })
  buckets = @($buckets.Keys | ForEach-Object { [ordered]@{ bucket = $_; files = $buckets[$_]; bytes = $bytesOfBucket[$_] } })
  top_folders = @($topList | ForEach-Object { [ordered]@{ folder = $_.Key; files = $_.Value.n; bytes = $_.Value.bytes } })
  biggest = @($biggest | ForEach-Object { [ordered]@{ path = $_.FullName.Substring($resolved.Length).TrimStart('\', '/').Replace('\', '/'); bytes = $_.Length } })
}
$jsonPath = Join-Path $OutDir 'game-tree-summary.json'
$json | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $jsonPath -Encoding UTF8

Say ''
Say "Wrote: $csvPath" 'Green'
Say "       $mdPath" 'Green'
Say "       $jsonPath" 'Green'
Say ''
