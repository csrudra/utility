<#
.SYNOPSIS
  Collects one machine-readable profile of a run, for an AI helper to read.

.DESCRIPTION
  An AI reading this repository knows the engine's source and two forks' source.
  It does not know your card, your driver, your pagefile, your game's API
  surface, which shaders fail to translate, or where your frame time goes. Those
  are what this collects - never the game's files.

  Everything here comes out of the emulator itself, on your machine:

    system.txt         card, VRAM, driver version, OS build, RAM, pagefile, disk
    budget.txt         what the 6 GB edition compiled in (or the stock build)
    config.txt         the configuration this PC resolved
    census.txt         the game's Xbox API surface: which imports are covered
                       and which are missing, most used first (no game content)
    shader-info.txt    the layout of the shader containers it finds (counts)
    translate.txt      which shaders the translator cannot handle yet (opt-in,
                       slow: it walks every shader)
    timeline.txt       a frame-by-frame timeline of GPU work (engine's own)
    shader-census.csv  per-shader instruction mix (engine's own)
    victory-*.log      the fork's own log of the run
    highlights.txt     the lines worth reading, pulled out of the log
    game-tree.csv      the game folder's structure (with -Tree): paths, sizes
    game-tree-summary.md  counts and bytes per extension, biggest files
    README-FIRST.txt   what is inside and what was removed

  Names are redacted before anything is written to the zip: your game path,
  your user folder and the install folder become <game>, <game-folder>,
  <user> and <install>.

  What is NOT collected, deliberately: no game file, no game asset, no
  texture, no shader binary, no save. Only counts, hashes, function names and
  timings - the same things the emulator prints in its own log.

.PARAMETER GameExe
  The game's executable. Default: the one in config.json.

.PARAMETER Minutes
  How long to wait for the run before asking you to quit the game (0: no
  limit). The run is never killed.

.PARAMETER NoRun
  Only the static parts: no game start.

.PARAMETER Translate
  Also walk every shader through the translator and record what it cannot
  handle (slow: minutes, once per build).

.PARAMETER Tree
  Also walk the game folder and record its structure - paths, sizes, counts,
  container-looking files - via collect-tree.ps1. Metadata only, no content.

.PARAMETER OutDir
  Where the zip goes. Default: the launcher's exports folder.

.EXAMPLE
  .\collect-profile.ps1
  .\collect-profile.ps1 -NoRun -Translate
#>
[CmdletBinding()]
param(
  [string]$GameExe,
  [int]$Minutes = 0,
  [switch]$NoRun,
  [switch]$Translate,
  [switch]$Tree,
  [string]$OutDir
)

$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot
$repoRoot = Split-Path -Parent $root

function Say([string]$text, [string]$colour = 'White') { Write-Host $text -ForegroundColor $colour }
function Fail([string]$text) { Say ''; Say "FAILED: $text" 'Red'; Say ''; exit 1 }

# ------------------------------------------------------------------ config --
$cfg = $null
$cfgPath = Join-Path $root 'config.json'
if (Test-Path $cfgPath) {
  try { $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json } catch { $cfg = $null }
}
if (-not $GameExe -and $cfg -and $cfg.gameExe) { $GameExe = [string]$cfg.gameExe }
$exe = $null
if ($cfg -and $cfg.harness) { $exe = [string]$cfg.harness }
if (-not $exe) { Fail 'No harness configured. Run START.cmd setup first (or pass a config.json with "harness").' }
if (-not (Test-Path $exe)) { Fail "The configured harness is not there: $exe" }
if (-not $GameExe -or -not (Test-Path $GameExe)) { Fail "The game executable was not found: '$GameExe'. Run setup, or pass -GameExe." }

$gameFolder = Split-Path -Parent $GameExe
$dataDir = if ($cfg -and $cfg.dataDir) { [string]$cfg.dataDir } else { Join-Path $root 'data' }
if (-not $OutDir) { $OutDir = Join-Path $dataDir 'exports' }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$stage = Join-Path $dataDir "profile-$stamp"
New-Item -ItemType Directory -Force -Path $stage, $OutDir | Out-Null

Say ''
Say '=========================================================' 'Cyan'
Say '   COLLECT A PROFILE FOR AN AI HELPER' 'Cyan'
Say '=========================================================' 'Cyan'
Say "  harness : $exe"
Say "  game    : $gameFolder"
Say "  folder  : $stage"
Say ''
Say '  No game file, texture or save is collected. Only counts, hashes,' 'DarkGray'
Say '  function names and timings, from the emulator itself.' 'DarkGray'
Say ''

# ------------------------------------------------------------------ system --
Say 'STEP 1/5  this machine...' 'Cyan'
$sys = New-Object System.Collections.Generic.List[string]
$sys.Add("collected      $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')")
$sys.Add("collected_by   collect-profile.ps1")
try {
  $os = Get-CimInstance Win32_OperatingSystem
  $sys.Add("os             $($os.Caption) build $($os.BuildNumber) $($os.OSArchitecture)")
  $sys.Add("ram_total_gb   $([math]::Round($os.TotalVisibleMemorySize / 1048576, 1))")
  $sys.Add("ram_free_gb    $([math]::Round($os.FreePhysicalMemory / 1048576, 1))")
  $sys.Add("commit_limit_gb $([math]::Round(($os.TotalVirtualMemorySize) / 1048576, 1))")
} catch { $sys.Add("os             (unavailable: $($_.Exception.Message))") }
try {
  $cs = Get-CimInstance Win32_ComputerSystem
  $sys.Add("cpu            $($cs.NumberOfLogicalProcessors) logical, $([math]::Round($cs.TotalPhysicalMemory / 1073741824, 1)) GB")
} catch { }
try {
  Get-CimInstance Win32_VideoController | Where-Object { $_.AdapterRAM -gt 0 -or $_.Name -match 'NVIDIA|Radeon' } | ForEach-Object {
    $vram = if ($_.AdapterRAM -gt 0) { [math]::Round($_.AdapterRAM / 1073741824, 2) } else { 0 }
    $sys.Add("gpu            $($_.Name) | driver $($_.DriverVersion) $($_.DriverDate) | vram_reported_gb $vram")
  }
} catch { }
try {
  Get-CimInstance Win32_PageFileUsage | ForEach-Object {
    $sys.Add("pagefile       $($_.Name) allocated_mb $($_.AllocatedBaseSize) peak_mb $($_.PeakUsage)")
  }
  $auto = (Get-CimInstance Win32_ComputerSystem).AutomaticManagedPagefile
  $sys.Add("pagefile_auto  $auto")
} catch { }
try {
  Get-PhysicalDisk | ForEach-Object { $sys.Add("disk           $($_.FriendlyName) | media $($_.MediaType) | bus $($_.BusType)") }
} catch { }
$sys.Add("note           vram_reported_gb is Win32_VideoController's 32-bit field: it")
$sys.Add("               under-reports cards above 4 GB. The fork's log (victory-*.log)")
$sys.Add("               has the DXGI budget, which is the number that matters.")
$sys | Set-Content (Join-Path $stage 'system.txt') -Encoding UTF8

# what the binary is
$exeInfo = New-Object System.Collections.Generic.List[string]
$exeInfo.Add("exe            $exe")
$exeInfo.Add(("exe_sha256     " + (Get-FileHash $exe -Algorithm SHA256).Hash))
$exeInfo.Add(("exe_size_mb    " + [math]::Round((Get-Item $exe).Length / 1048576, 1)))
$exeInfo.Add(("exe_built      " + (Get-Item $exe).LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')))
$manifest = Join-Path (Split-Path -Parent $exe) '6GB-EDITION.txt'
if (Test-Path $manifest) {
  $exeInfo.Add('manifest       6GB-EDITION.txt')
  Get-Content $manifest | Where-Object { $_ -notmatch '^\s{2}' } | ForEach-Object { $exeInfo.Add("  $_") }
} else {
  $exeInfo.Add('manifest       (none: this is not a 6 GB edition build)')
}
$exeInfo | Set-Content (Join-Path $stage 'binary.txt') -Encoding UTF8

# --------------------------------------------------- what the binary knows --
Say 'STEP 2/5  asking the binary what it was built for...' 'Cyan'
foreach ($pair in @(@('budget', 'budget.txt'), @('config', 'config.txt'))) {
  $name = $pair[0]; $file = $pair[1]
  $out = (& $exe $name 2>&1) -join "`r`n"
  if (-not $out) { $out = "(no output from 'victory $name')" }
  $out | Set-Content (Join-Path $stage $file) -Encoding UTF8
  Say "  $name -> $file" 'DarkGray'
}

# ------------------------------------------------------- the game's surface --
Say 'STEP 3/5  the game''s API surface (no game content)...' 'Cyan'
$census = (& $exe census $gameFolder --missing 2>&1) -join "`r`n"
if (-not $census) { $census = "(no output from 'victory census')" }
$census | Set-Content (Join-Path $stage 'census.txt') -Encoding UTF8
Say '  census -> census.txt' 'DarkGray'
$shaders = (& $exe shader-info $gameFolder --verbose 2>&1) -join "`r`n"
if (-not $shaders) { $shaders = "(no output from 'victory shader-info')" }
$shaders | Set-Content (Join-Path $stage 'shader-info.txt') -Encoding UTF8
Say '  shader container layout -> shader-info.txt' 'DarkGray'
if ($Translate) {
  Say '  walking every shader through the translator (slow)...' 'DarkGray'
  $tr = (& $exe translate $gameFolder --list 2>&1) -join "`r`n"
  if (-not $tr) { $tr = "(no output from 'victory translate')" }
  $tr | Set-Content (Join-Path $stage 'translate.txt') -Encoding UTF8
}
if ($Tree) {
  Say '  the game folder''s structure (paths and sizes, no content)...' 'DarkGray'
  & (Join-Path $root 'collect-tree.ps1') -Folder $gameFolder -OutDir $stage | Out-Null
}

# -------------------------------------------------------------------- run ---
if (-not $NoRun) {
  Say 'STEP 4/5  one instrumented run - play normally, then quit the game...' 'Cyan'
  $timeline = Join-Path $stage 'timeline.txt'
  $censusCsv = Join-Path $stage 'shader-census.csv'
  # The engine writes every line, colourless, to this file (VICTORY_LOG_FILE):
  # cleaner than scraping a console pipe, and it cannot be mixed up with the
  # launcher's own output.
  $env:VICTORY_LOG_FILE = (Join-Path $stage 'victory-engine.log')
  $env:VICTORY_TIMELINE = $timeline
  $env:VICTORY_TIMELINE_AT = '10'
  $env:VICTORY_TIMELINE_FRAMES = '3'
  $env:VICTORY_SHADER_CENSUS = $censusCsv
  Say '  timeline and shader census are on for this run (VICTORY_TIMELINE,' 'DarkGray'
  Say '  VICTORY_SHADER_CENSUS). They cost a little frame time; that is fine,' 'DarkGray'
  Say '  nothing measured here is a benchmark.' 'DarkGray'
  Say ''
  $started = Get-Date
  $proc = Start-Process -FilePath $exe -ArgumentList @('play', ('"{0}"' -f $GameExe)) -PassThru
  if ($Minutes -gt 0) {
    while (-not $proc.HasExited -and ((Get-Date) - $started).TotalMinutes -lt $Minutes) { Start-Sleep -Seconds 5 }
  }
  if (-not $proc.HasExited) {
    Say ''
    Say '  Quit the game when you have played enough; collection goes on after that.' 'Yellow'
    $proc.WaitForExit()
  }
  Say ("  run over after {0:n0} s" -f ((Get-Date) - $started).TotalSeconds) 'DarkGray'
  foreach ($name in @('VICTORY_TIMELINE', 'VICTORY_TIMELINE_AT', 'VICTORY_TIMELINE_FRAMES', 'VICTORY_SHADER_CENSUS', 'VICTORY_LOG_FILE')) {
    Remove-Item -Path ("Env:" + $name) -ErrorAction SilentlyContinue
  }
  # The fork's own log, which carries its memory lines.
  $forkLogs = $null
  try { $forkLogs = Join-Path $env:LOCALAPPDATA 'victory\logs' } catch { }
  if ($forkLogs -and (Test-Path $forkLogs)) {
    Get-ChildItem $forkLogs -Filter '*.log' -ErrorAction SilentlyContinue |
      Sort-Object LastWriteTime | Select-Object -Last 2 | ForEach-Object {
        Copy-Item $_.FullName (Join-Path $stage ('victory-' + $_.Name))
      }
    Say '  the fork''s own log -> victory-*.log' 'DarkGray'
  }
} else {
  Say 'STEP 4/5  skipped (-NoRun)' 'DarkGray'
}

# -------------------------------------------------------------- highlights --
# The log is a mess because eighty lines every five seconds are frame
# statistics. These are the lines a reader wants first, and the counts that say
# whether the log lost any (the writer drops lines rather than stalling a frame).
$interesting = 'WARN|ERROR|device lost|device removed|out of memory|evict|budget|dropped|missing|fail|refus|reset|dlss|streamline|framegen|frame gen|no room'
$highlights = New-Object System.Collections.Generic.List[string]
$highlights.Add('# Lines worth reading first')
$highlights.Add('')
$highlights.Add('Pulled out by collect-profile.ps1; the full log is next to this file.')
$highlights.Add('')
Get-ChildItem $stage -File | Where-Object { $_.Extension -in '.log', '.txt' } | ForEach-Object {
  $name = $_.Name
  $hits = @(Select-String -LiteralPath $_.FullName -Pattern $interesting -ErrorAction SilentlyContinue)
  $total = (Get-Content -LiteralPath $_.FullName -ErrorAction SilentlyContinue | Measure-Object -Line).Lines
  if ($hits.Count -gt 0 -or $total -gt 0) {
    $highlights.Add(("## {0}: {1} lines, {2} matching" -f $name, $total, $hits.Count))
    $highlights.Add('')
    $shown = 0
    foreach ($hit in $hits) {
      if ($shown -ge 120) { $highlights.Add(('- ... and {0} more matching lines' -f ($hits.Count - $shown))); break }
      $highlights.Add(('- ' + $hit.Line.Trim()))
      $shown++
    }
    $highlights.Add('')
  }
}
$highlights | Set-Content (Join-Path $stage 'highlights.txt') -Encoding UTF8

# --------------------------------------------------------------- redaction --
Say 'STEP 5/5  removing your paths, then packing...' 'Cyan'
$replacements = [ordered]@{}
$replacements[$exe] = '<install>\victory.exe'
$replacements[(Split-Path -Parent $exe)] = '<install>'
$replacements[$GameExe] = '<game>\game.exe'
$replacements[$gameFolder] = '<game-folder>'
if ($env:USERPROFILE) { $replacements[$env:USERPROFILE] = '<user>' }
$replacements[$repoRoot] = '<repo>'
$replacements[$dataDir] = '<data>'

Get-ChildItem $stage -File | Where-Object { $_.Extension -in '.txt', '.log', '.csv', '.json' } | ForEach-Object {
  $text = Get-Content $_.FullName -Raw -ErrorAction SilentlyContinue
  if ($null -eq $text) { return }
  foreach ($from in $replacements.Keys) {
    if ($from -and $from.Length -gt 3) { $text = $text.Replace($from, $replacements[$from]) }
  }
  # Any other user profile path, and bare drive letters of the game disk.
  $text = [regex]::Replace($text, '(?i)[A-Z]:\\Users\\[^\\\s"]+', '<drive>:\Users\<user>')
  Set-Content -LiteralPath $_.FullName -Value $text -Encoding UTF8 -NoNewline
}

$readme = @(
  'PROFILE BUNDLE - what this is',
  '',
  'Collected by harness\collect-profile.ps1 from a machine running the VIctory',
  'compatibility layer. Read system.txt first, then budget.txt/binary.txt (what',
  'the binary was built for), then census.txt (the game''s API surface), then',
  'timeline.txt and the victory-*.log of the run.',
  '',
  'NOT in here, deliberately: no game file, no game asset, no texture, no shader',
  'binary, no save. Only counts, hashes, function names and timings - what the',
  'emulator itself prints in its log. Paths were replaced with <game>,',
  '<game-folder>, <install>, <user>, <repo>, <data>.',
  '',
  'highlights.txt is the log with the noise removed (warnings, errors, memory,',
  'device, DLSS lines), pulled out by the collector. digest.md/json are written',
  'later by harness\logdigest.py, which turns every line into a structured event.',
  '',
  'Missing files mean a step did not run: timeline.txt only appears if the run',
  'lasted past VICTORY_TIMELINE_AT (10 s) and presented; translate.txt only with',
  '-Translate.'
)
$readme | Set-Content (Join-Path $stage 'README-FIRST.txt') -Encoding UTF8

$zip = Join-Path $OutDir "profile-$stamp.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force
$size = [math]::Round((Get-Item $zip).Length / 1024, 0)
Remove-Item $stage -Recurse -Force

Say ''
Say "Bundle: $zip  ($size KB)" 'Green'
Say '  Send that one file. It is small because it holds counts, not content.' 'DarkGray'
Say ''
