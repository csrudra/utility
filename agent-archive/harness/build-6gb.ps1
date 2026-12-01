<#
.SYNOPSIS
  Builds the 6 GB / 16 GB edition of the harness from source.

.DESCRIPTION
  Unlike [1] PLAY, this does not pass memory limits as environment variables.
  It downloads one of the upstreams in build\6gb\targets.json, applies that
  target's edits in build\6gb\<target>\edits.json - memory defaults compiled
  into the code, a card budget that does not depend on what the driver reports,
  and a `victory budget` command - then builds it.

  Afterwards the executable is checked: `victory budget` must print the edition
  string, or the build is rejected. A manifest next to the executable records
  the upstream commit, every patched file's hash and the budget, so a log says
  exactly which binary ran.

.PARAMETER Target
  Which upstream: `nvidia` (VIctory-NVIDIA, the default) or `ccs03`. See
  build\6gb\targets.json.

.PARAMETER Ref
  Branch, tag or commit of the upstream. Default: the commit in
  build\6gb\targets.json, which the patch table was checked against. Use
  -Ref <branch> to try the current tip.

.PARAMETER Measured
  Also compile in the settings that ImTaneax/VIctory-RTX3050-4gb measured on a
  4 GB / 16 GB laptop and our source can honour - one join value today; see
  build\6gb\nvidia\PORTED_FROM_RTX3050.md for the evidence and for the
  candidates that were deliberately left out.

.PARAMETER LevelsOnDemand
  Also apply a target's experimental group (CCS03 only: levels given memory on
  demand, blurred instead of black textures on a full card).

.PARAMETER Lto
  Also build with thin LTO and one codegen unit (slower build, faster run).

.PARAMETER Check
  Dry run: download the source if needed, verify every edit against it, print what
  would change - then stop without writing anything or building. Takes about a
  minute and answers "is this table still valid for this source?" before a
  20-60 minute build.

.PARAMETER NoBuild
  Stop after patching (prints the source path).

.PARAMETER Force
  Download the source again even if a tree is already there.

.PARAMETER Install
  Point config.json at the built executable and set the engine profile.

.EXAMPLE
  .\build-6gb.ps1

.EXAMPLE
  .\build-6gb.ps1 -Target ccs03 -Lto -Install
#>
[CmdletBinding()]
param(
  [string]$Target,
  [string]$Ref,
  [string]$WorkDir,
  [switch]$Measured,
  [switch]$LevelsOnDemand,
  [switch]$Lto,
  [switch]$Check,
  [switch]$NoBuild,
  [switch]$Force,
  [switch]$Install
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$repoRoot = Split-Path -Parent $root
$targetsPath = Join-Path $repoRoot 'build\6gb\targets.json'
if (-not (Test-Path $targetsPath)) { Write-Host "FAILED: missing $targetsPath" -ForegroundColor Red; exit 1 }
$spec = Get-Content $targetsPath -Raw | ConvertFrom-Json
if (-not $Target) { $Target = [string]$spec.default }
$record = @($spec.targets) | Where-Object { $_.id -eq $Target } | Select-Object -First 1
if (-not $record) {
  Write-Host "FAILED: no target '$Target' in build\6gb\targets.json (have: $((@($spec.targets) | ForEach-Object { $_.id }) -join ', '))" -ForegroundColor Red
  exit 1
}

# The commit the anchors in build\6gb\<target>\edits.json were checked against.
if (-not $Ref) { $Ref = [string]$record.verified_commit }
# `levels` is a CCS03-only group (levels given memory on demand).
$useLevels = [bool]$LevelsOnDemand -and ($Target -eq 'ccs03')
if ($LevelsOnDemand -and -not $useLevels) {
  Write-Host "Note: levels-on-demand is a CCS03 group; not applied to '$Target'." -ForegroundColor Yellow
}

if (-not $WorkDir) { $WorkDir = Join-Path $root ([string]$record.workdir).Replace('/', '\') }
$srcDir = Join-Path $WorkDir 'src'
$logDir = Join-Path $WorkDir 'logs'
$exeName = Split-Path -Leaf ([string]$record.exe)
New-Item -ItemType Directory -Force -Path $WorkDir, $logDir | Out-Null

function Get-TextSha256([string]$path) {
  # A table's identity must not depend on the checkout's line endings: a Windows
  # git checkout of an LF file has a different raw SHA-256 for identical content.
  # Hash the text with CRLF normalised to LF, so it matches build\6gb\targets.json.
  $text = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8).Replace("`r`n", "`n")
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try { $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($text)) } finally { $sha.Dispose() }
  return ([System.BitConverter]::ToString($bytes)).Replace('-', '')
}
function Say([string]$text, [string]$colour = 'White') { Write-Host $text -ForegroundColor $colour }
function Fail([string]$text) { Write-Host ''; Write-Host "FAILED: $text" -ForegroundColor Red; Write-Host ''; exit 1 }

function Get-Web([string]$url, [string]$dest) {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $wc = New-Object System.Net.WebClient
  $wc.Headers.Add('User-Agent', 'utility-6gb-build')
  $wc.DownloadFile($url, $dest)
}

function Resolve-Commit([string]$repo, [string]$ref) {
  if ($ref -match '^[0-9a-fA-F]{40}$') { return $ref.ToLowerInvariant() }
  $sha = $null
  $git = Get-Command git -ErrorAction SilentlyContinue
  if ($git) {
    $line = & $git.Source ls-remote "https://github.com/$repo" "refs/heads/$ref" 2>$null
    if ($LASTEXITCODE -eq 0 -and $line) { $sha = ([string]$line -split '\s+')[0] }
  }
  if (-not $sha) {
    try {
      $r = Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/$repo/commits/$ref" `
        -Headers @{ 'User-Agent' = 'utility-6gb-build' }
      $sha = [string]$r.sha
    } catch { $sha = $null }
  }
  if (-not $sha) { Fail "Could not resolve '$ref' in $repo to a commit (no git and no GitHub API reachable)." }
  return $sha.ToLowerInvariant()
}

$repo = [string]$record.repo
Write-Host ''
Say '=========================================================' 'Cyan'
Say ("   BUILD THE 6 GB / 16 GB EDITION  -  {0}" -f $record.name) 'Cyan'
Say '=========================================================' 'Cyan'
Say '  Memory limits are compiled into the code here, not passed'
Say '  as environment variables. Expect a long build (20-60 min).'
Say ''

# The table's identity goes into the log before anything is downloaded. When a
# build fails, the first question is which table it read; this is the answer.
$tablePath = Join-Path (Join-Path $repoRoot ('build\6gb\' + $Target)) 'edits.json'
if (-not (Test-Path $tablePath)) { Fail "Missing patch table: $tablePath" }
$tableSha = Get-TextSha256 $tablePath
$tableEntries = 'unreadable'
try {
  # Windows PowerShell 5.1's ConvertFrom-Json writes a JSON array to the pipeline
  # as ONE object, so @(... | ConvertFrom-Json).Count is 1 even for a 16-entry
  # table. Assign the result first, then count the value - measuring the pipeline
  # measured the wrapper.
  $parsedTable = ([System.IO.File]::ReadAllText($tablePath, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
  $tableEntries = @($parsedTable).Count
} catch { }
$expectedEntries = 0
if ($record.PSObject.Properties['expected_entries']) { $expectedEntries = [int]$record.expected_entries }
Say ("Table    : {0} entries{1}, sha256 {2}" -f $tableEntries, $(if ($expectedEntries -gt 0) { " (expected $expectedEntries)" } else { '' }), $tableSha) 'DarkGray'
if ($expectedEntries -gt 0 -and ($tableEntries -isnot [string]) -and ($tableEntries -ne $expectedEntries)) {
  Say ("  this table does not match the one that ships: {0} of {1} entries - REPAIR-TABLES.bat restores it" -f $tableEntries, $expectedEntries) 'Yellow'
}
if ($tableEntries -is [string]) {
  Say '  the table is not readable JSON - run with -Check to see why' 'Yellow'
}

# ---------------------------------------------------------------- 1. source
$readme = Join-Path $srcDir 'Cargo.toml'
$sha = Resolve-Commit $repo $Ref
Say "Upstream : $repo @ $sha" 'DarkGray'

# A tree left behind by a failed run is not safe to patch again: the new file
# was copied in, so budget.rs exists while lib.rs never got its `pub mod budget;`,
# and a plain retry fails in exactly the same place. Replace it.
if (-not $Force -and (Test-Path $readme)) {
  $halfBudget = Join-Path $srcDir 'crates\victory-core\src\budget.rs'
  $halfLib = Join-Path $srcDir 'crates\victory-core\src\lib.rs'
  $halfWired = ((Test-Path $halfLib) -and (Select-String -Path $halfLib -Pattern 'pub mod budget;' -SimpleMatch -Quiet))
  if ((Test-Path $halfBudget) -and -not $halfWired) {
    Say '  the tree in place is half-patched (budget.rs without pub mod budget;) - replacing it' 'Yellow'
    Remove-Item -Path $srcDir -Recurse -Force
  }
}

if ($Force -or -not (Test-Path $readme)) {
  if (Test-Path $srcDir) { Remove-Item -Path $srcDir -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $srcDir | Out-Null

  $zip = Join-Path $WorkDir "$Target-$sha.zip"
  if ($Force -or -not (Test-Path $zip)) {
    Say 'STEP 1/5  downloading the source...' 'Cyan'
    try {
      Get-Web "https://codeload.github.com/$repo/zip/$sha" $zip
    } catch {
      Fail "Download failed: $($_.Exception.Message)`n  URL: https://codeload.github.com/$repo/zip/$sha"
    }
  } else {
    Say 'STEP 1/5  source archive already downloaded' 'DarkGray'
  }

  $expand = Join-Path $WorkDir 'unzip'
  if (Test-Path $expand) { Remove-Item -Path $expand -Recurse -Force }
  Expand-Archive -Path $zip -DestinationPath $expand -Force
  $inner = Get-ChildItem -Path $expand -Directory | Select-Object -First 1
  if (-not $inner) { Fail 'The archive did not contain a source folder.' }
  Copy-Item -Path (Join-Path $inner.FullName '*') -Destination $srcDir -Recurse -Force
  Remove-Item -Path $expand -Recurse -Force
} else {
  Say 'STEP 1/5  using the source tree already in place (-Force downloads again)' 'DarkGray'
}

# ---------------------------------------------------------------- 2. patch
Say 'STEP 2/5  applying the 6 GB edition edits...' 'Cyan'
$patchArgs = @{ Source = $srcDir; Target = $Target }
if ($Measured) { $patchArgs.Measured = $true }
if ($useLevels) { $patchArgs.LevelsOnDemand = $true }
if ($Lto) { $patchArgs.Lto = $true }
if ($Check) { $patchArgs.Check = $true }
& (Join-Path $root 'patch-6gb.ps1') @patchArgs
$patchCode = $LASTEXITCODE

if ($Check) {
  if ($patchCode -ne 0) {
    Fail ("Dry run failed, so nothing would be built (patch-6gb.ps1 exit {0}).`n  The message above says which entry did not match: a stale table, or a source revision the table was not written for." -f $patchCode)
  }
  Say ''
  Say 'DRY RUN OK: every edit in the table matches this source exactly once.' 'Green'
  Say '  Nothing was written and nothing was built.' 'DarkGray'
  Say '  Run again without -Check to patch and build.' 'DarkGray'
  exit 0
}
# Post-condition, independent of exit codes: the budget module is in the tree
# and the crate declares it. A half-patched tree must not be built.
$budgetFile = Join-Path $srcDir 'crates\victory-core\src\budget.rs'
$coreLib = Join-Path $srcDir 'crates\victory-core\src\lib.rs'
$wired = (Test-Path $coreLib) -and (Select-String -Path $coreLib -Pattern 'pub mod budget;' -SimpleMatch -Quiet)
if ($patchCode -ne 0 -or -not (Test-Path $budgetFile) -or -not $wired) {
  Fail ('The edits did not apply completely to this source revision, so nothing was built.' +
        "`n  table             : $tablePath" +
        "`n  table entries     : $tableEntries (sha256 $tableSha)" +
        "`n  patch-6gb.ps1     : exit $patchCode" +
        "`n  budget.rs present : $([bool](Test-Path $budgetFile))" +
        "`n  lib.rs declares it: $wired" +
        "`n  If the table line above shows a different entry count or the header printed" +
        "`n  'not usable', the table on disk is not the one that ships:" +
        "`n  double-click REPAIR-TABLES.bat, then run this again.")
}

if ($NoBuild) {
  Say ''
  Say "Patched source ready: $srcDir" 'Green'
  Say ("  Build it with: cargo {0}" -f ((@($record.build_args) | ForEach-Object { [string]$_ }) -join ' ')) 'DarkGray'
  exit 0
}

# ---------------------------------------------------------------- 3. cargo
Say 'STEP 3/5  looking for the build tools...' 'Cyan'
$cargo = $null
$cargoCmd = Get-Command cargo -ErrorAction SilentlyContinue
if ($cargoCmd) { $cargo = $cargoCmd.Source }
if (-not $cargo) {
  $guess = Join-Path $env:USERPROFILE '.cargo\bin\cargo.exe'
  if (Test-Path $guess) { $cargo = $guess }
}
if (-not $cargo) {
  Fail 'Rust/cargo was not found. Run the launcher once (START.cmd -> full auto setup) to install it, then run this again.'
}
Say "  cargo: $cargo" 'DarkGray'
$cargoVersion = (& $cargo --version) -join ' '

$buildArgs = @($record.build_args | ForEach-Object { [string]$_ })

# ---------------------------------------------------------------- 4. build
Say 'STEP 4/5  building (this is the long part)...' 'Cyan'
$outLog = Join-Path $logDir 'build-out.log'
$errLog = Join-Path $logDir 'build-err.log'
foreach ($f in @($outLog, $errLog)) { if (Test-Path $f) { Remove-Item $f -Force } }

$started = Get-Date
$proc = Start-Process -FilePath $cargo `
  -ArgumentList $buildArgs `
  -WorkingDirectory $srcDir -NoNewWindow -PassThru `
  -RedirectStandardOutput $outLog -RedirectStandardError $errLog
while (-not $proc.HasExited) {
  Start-Sleep -Seconds 20
  $mins = [int]((Get-Date) - $started).TotalMinutes
  Write-Host "    still building... ($mins min elapsed)" -ForegroundColor DarkGray
}
$proc.WaitForExit()
$code = $proc.ExitCode
Say ("  cargo exit code: {0}  ({1} min)" -f $code, [int]((Get-Date) - $started).TotalMinutes) 'DarkGray'
if ($code -ne 0) {
  Say ''
  Say '  Last lines of build-err.log:' 'Red'
  Get-Content $errLog -Tail 25 -ErrorAction SilentlyContinue | ForEach-Object { Say "    $_" 'Red' }
  Say ''
  Fail "The build failed. Nothing was installed. Logs: $logDir"
}

$built = Join-Path $srcDir ("target\release\" + $exeName)
if (-not (Test-Path $built)) { Fail "cargo succeeded but $built is missing." }

# ---------------------------------------------------------------- 5. verify
Say 'STEP 5/5  checking that the binary carries the budget...' 'Cyan'
$verifyArgs = @(@($record.verify_args) | ForEach-Object { [string]$_ })
$budget = (& $built @verifyArgs) -join "`n"
if ($budget -notmatch '6 GB / 16 GB edition') {
  Say $budget 'Yellow'
  Fail 'The built executable does not report the 6 GB edition; the patch did not reach the binary. Nothing was installed.'
}

$installed = Join-Path $WorkDir $exeName
Copy-Item -Path $built -Destination $installed -Force
$budget | Set-Content -Path (Join-Path $WorkDir 'budget.txt') -Encoding UTF8

$tablePath = Join-Path $repoRoot ("build\6gb\$Target\edits.json")
$tableHash = Get-TextSha256 $tablePath
$groups = @('core')
if ($Measured) { $groups += 'measured' }
if ($useLevels) { $groups += 'levels' }
if ($Lto) { $groups += 'lto' }

$manifest = @(
  'edition=6gb-1',
  'edition_name=6 GB / 16 GB edition',
  "target=$Target",
  ("target_name=" + $record.name),
  "built_at=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')",
  "upstream_repo=$repo",
  "upstream_ref=$Ref",
  "upstream_commit=$sha",
  "patch_groups=$($groups -join ',')",
  "patch_table_sha256=$tableHash",
  "cargo=$cargoVersion",
  'verification=victory budget printed the edition string',
  'patched_files:'
)
Get-ChildItem -Path $srcDir -Recurse -File |
  Where-Object { $_.FullName -notmatch '\\target\\' -and ($_.Extension -eq '.rs' -or $_.Name -eq 'Cargo.toml') } |
  ForEach-Object {
    $h = (Get-FileHash $_.FullName -Algorithm SHA256).Hash
    $rel = $_.FullName.Substring($srcDir.Length).TrimStart('\', '/')
    $manifest += "  $rel  $h"
  }
$manifest += 'budget:'
foreach ($line in ($budget -split "`n")) { $manifest += "  $line" }
$manifestPath = Join-Path $WorkDir '6GB-EDITION.txt'
$manifest | Set-Content -Path $manifestPath -Encoding UTF8

Say ''
Say "Built and verified: $installed" 'Green'
Say "  manifest : $manifestPath" 'DarkGray'
Say "  budget   : $(Join-Path $WorkDir 'budget.txt')" 'DarkGray'
Say ''
Say $budget 'DarkGray'
Say ''

if ($Install) {
  $cfgPath = Join-Path $root 'config.json'
  $cfg = $null
  if (Test-Path $cfgPath) {
    try { $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json } catch { $cfg = $null }
  }
  if (-not $cfg) { $cfg = [PSCustomObject]@{} }
  $cfg | Add-Member -NotePropertyName engine -NotePropertyValue ([string]$record.engine) -Force
  $cfg | Add-Member -NotePropertyName harness -NotePropertyValue $installed -Force
  $cfg | Add-Member -NotePropertyName buildEdition -NotePropertyValue '6gb-1' -Force
  $cfg | ConvertTo-Json -Depth 8 | Set-Content -Path $cfgPath -Encoding UTF8
  Say ("config.json now points at this build (engine " + $record.engine + ", edition 6gb-1).") 'Green'
  Say '  Start the game with START.cmd -> [1] PLAY.' 'DarkGray'
} else {
  Say 'Next: run this again with -Install, or point config.json at the executable above.' 'Yellow'
}
Say ''
