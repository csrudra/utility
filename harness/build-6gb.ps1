<#
.SYNOPSIS
  Builds the 6 GB / 16 GB edition of the harness from source.

.DESCRIPTION
  Unlike [1] PLAY, this does not pass memory limits as environment variables.
  It downloads the VIctory source (CCS03 branch, pinned to a commit), applies
  the edits in build\6gb\edits.json - memory defaults compiled into the code,
  a hard texture ceiling, and a `victory budget` command - then builds it.

  Afterwards the executable is checked: `victory budget` must print the edition
  string, or the build is rejected. A manifest next to the executable records
  the upstream commit, every patched file's hash and the budget, so a log says
  exactly which binary ran.

.PARAMETER Ref
  Branch, tag or commit of JozefDeTremmerie/CCS03. Default: the commit in
  build\6gb\upstream.json, which the patch table was checked against. Use
  -Ref ccs03 to try the current branch tip.

.PARAMETER LevelsOnDemand
  Also compile in levels-given-memory-on-demand (experimental; blurred instead
  of black textures on a full card).

.PARAMETER Lto
  Also build with thin LTO and one codegen unit (slower build, faster run).

.PARAMETER NoBuild
  Stop after patching (prints the source path).

.PARAMETER Force
  Download the source again even if a tree is already there.

.PARAMETER Install
  Point config.json at the built executable and set the engine to ccs03.

.EXAMPLE
  .\build-6gb.ps1

.EXAMPLE
  .\build-6gb.ps1 -Lto -Install

.EXAMPLE
  .\build-6gb.ps1 -Ref ccs03 -NoBuild
#>
[CmdletBinding()]
param(
  [string]$Ref,
  [string]$WorkDir,
  [switch]$LevelsOnDemand,
  [switch]$Lto,
  [switch]$NoBuild,
  [switch]$Force,
  [switch]$Install
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$repoRoot = Split-Path -Parent $root

# Which upstream commit the anchors in build\6gb\edits.json were checked
# against. Pinning it means the first build works; -Ref ccs03 (or any branch,
# tag or commit) tries something newer and fails loudly if an anchor moved.
if (-not $Ref) {
  $meta = Join-Path $repoRoot 'build\6gb\upstream.json'
  if (Test-Path $meta) {
    try { $Ref = [string](Get-Content $meta -Raw | ConvertFrom-Json).verified_commit } catch { $Ref = 'ccs03' }
  }
  if (-not $Ref) { $Ref = 'ccs03' }
}
if (-not $WorkDir) { $WorkDir = Join-Path $root 'setup\ccs03-6gb' }
$srcDir = Join-Path $WorkDir 'src'
$logDir = Join-Path $WorkDir 'logs'
New-Item -ItemType Directory -Force -Path $WorkDir, $logDir | Out-Null

function Say([string]$text, [string]$colour = 'White') { Write-Host $text -ForegroundColor $colour }
function Fail([string]$text) { Write-Host ''; Write-Host "FAILED: $text" -ForegroundColor Red; Write-Host ''; exit 1 }

function Get-Web([string]$url, [string]$dest) {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $wc = New-Object System.Net.WebClient
  $wc.Headers.Add('User-Agent', 'utility-6gb-build')
  $wc.DownloadFile($url, $dest)
}

function Resolve-Commit([string]$ref) {
  if ($ref -match '^[0-9a-fA-F]{40}$') { return $ref.ToLowerInvariant() }
  $sha = $null
  $git = Get-Command git -ErrorAction SilentlyContinue
  if ($git) {
    $line = & $git.Source ls-remote "https://github.com/JozefDeTremmerie/CCS03" "refs/heads/$ref" 2>$null
    if ($LASTEXITCODE -eq 0 -and $line) { $sha = ([string]$line -split '\s+')[0] }
  }
  if (-not $sha) {
    try {
      $r = Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/JozefDeTremmerie/CCS03/commits/$ref" `
        -Headers @{ 'User-Agent' = 'utility-6gb-build' }
      $sha = [string]$r.sha
    } catch { $sha = $null }
  }
  if (-not $sha) { Fail "Could not resolve '$ref' to a commit (no git and no GitHub API reachable)." }
  return $sha.ToLowerInvariant()
}

Write-Host ''
Say '=========================================================' 'Cyan'
Say '   BUILD THE 6 GB / 16 GB EDITION  (source-level)'         'Cyan'
Say '=========================================================' 'Cyan'
Say '  Memory limits are compiled into the code here, not passed'
Say '  as environment variables. Expect a long build (20-60 min).'
Say ''

# ---------------------------------------------------------------- 1. source
$readme = Join-Path $srcDir 'Cargo.toml'
$sha = Resolve-Commit $Ref
Say "Upstream : JozefDeTremmerie/CCS03 @ $sha" 'DarkGray'

if ($Force -or -not (Test-Path $readme)) {
  if (Test-Path $srcDir) { Remove-Item -Path $srcDir -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $srcDir | Out-Null

  $zip = Join-Path $WorkDir "ccs03-$sha.zip"
  if ($Force -or -not (Test-Path $zip)) {
    Say 'STEP 1/5  downloading the source...' 'Cyan'
    try {
      Get-Web "https://codeload.github.com/JozefDeTremmerie/CCS03/zip/$sha" $zip
    } catch {
      Fail "Download failed: $($_.Exception.Message)`n  URL: https://codeload.github.com/JozefDeTremmerie/CCS03/zip/$sha"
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
$patchArgs = @{ Source = $srcDir }
if ($LevelsOnDemand) { $patchArgs.LevelsOnDemand = $true }
if ($Lto) { $patchArgs.Lto = $true }
& (Join-Path $root 'patch-6gb.ps1') @patchArgs
# Post-condition, independent of exit codes: the budget module is in the tree
# and the crate actually declares it. A half-patched tree must not be built.
$budgetFile = Join-Path $srcDir 'crates\victory-core\src\budget.rs'
$coreLib = Join-Path $srcDir 'crates\victory-core\src\lib.rs'
$wired = (Test-Path $coreLib) -and (Select-String -Path $coreLib -Pattern 'pub mod budget;' -SimpleMatch -Quiet)
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $budgetFile) -or -not $wired) {
  Fail ('The edits did not apply completely to this source revision, so nothing was built.' +
        "`n  budget.rs present : $([bool](Test-Path $budgetFile))" +
        "`n  lib.rs declares it: $wired")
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
  Fail "Rust/cargo was not found. Run the launcher once (START.cmd -> full auto setup) to install it, then run this again."
}
Say "  cargo: $cargo" 'DarkGray'
$cargoVersion = (& $cargo --version) -join ' '

if ($NoBuild) {
  Say ''
  Say "Patched source ready: $srcDir" 'Green'
  Say '  Build it with: cargo build --release -p victory' 'DarkGray'
  exit 0
}

# ---------------------------------------------------------------- 4. build
Say 'STEP 4/5  building (this is the long part)...' 'Cyan'
$outLog = Join-Path $logDir 'build-out.log'
$errLog = Join-Path $logDir 'build-err.log'
foreach ($f in @($outLog, $errLog)) { if (Test-Path $f) { Remove-Item $f -Force } }

$started = Get-Date
$proc = Start-Process -FilePath $cargo `
  -ArgumentList 'build', '--release', '-p', 'victory' `
  -WorkingDirectory $srcDir -NoNewWindow -PassThru `
  -RedirectStandardOutput $outLog -RedirectStandardError $errLog
while (-not $proc.HasExited) {
  Start-Sleep -Seconds 15
  $mins = [int]((Get-Date) - $started).TotalMinutes
  Write-Host "    still building... ($mins min elapsed)" -ForegroundColor DarkGray
}
$proc.WaitForExit()
$code = $proc.ExitCode
Say "  cargo exit code: $code  ($([int]((Get-Date) - $started).TotalMinutes) min)" 'DarkGray'
if ($code -ne 0) {
  Say ''
  Say '  Last lines of build-err.log:' 'Red'
  Get-Content $errLog -Tail 25 -ErrorAction SilentlyContinue | ForEach-Object { Say "    $_" 'Red' }
  Say ''
  Fail "The build failed. Nothing was installed. Logs: $logDir"
}

$built = Join-Path $srcDir 'target\release\victory.exe'
if (-not (Test-Path $built)) { Fail "cargo succeeded but $built is missing." }

# ---------------------------------------------------------------- 5. verify
Say 'STEP 5/5  checking that the binary carries the budget...' 'Cyan'
$budget = (& $built budget) -join "`n"
if ($budget -notmatch '6 GB / 16 GB edition') {
  Say $budget 'Yellow'
  Fail 'The built executable does not report the 6 GB edition; the patch did not reach the binary. Nothing was installed.'
}

$installed = Join-Path $WorkDir 'victory.exe'
Copy-Item -Path $built -Destination $installed -Force
$budget | Set-Content -Path (Join-Path $WorkDir 'budget.txt') -Encoding UTF8

$tableHash = (Get-FileHash (Join-Path $repoRoot 'build\6gb\edits.json') -Algorithm SHA256).Hash
$groups = @('core')
if ($LevelsOnDemand) { $groups += 'levels' }
if ($Lto) { $groups += 'lto' }

$manifest = @(
  'edition=6gb-1',
  'edition_name=6 GB / 16 GB edition',
  "built_at=$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss K')",
  'upstream_repo=JozefDeTremmerie/CCS03',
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
  $cfg | Add-Member -NotePropertyName engine  -NotePropertyValue 'ccs03' -Force
  $cfg | Add-Member -NotePropertyName harness -NotePropertyValue $installed -Force
  $cfg | Add-Member -NotePropertyName buildEdition -NotePropertyValue '6gb-1' -Force
  $cfg | ConvertTo-Json -Depth 8 | Set-Content -Path $cfgPath -Encoding UTF8
  Say "config.json now points at this build (engine ccs03, edition 6gb-1)." 'Green'
  Say '  Start the game with START.cmd -> [1] PLAY.' 'DarkGray'
} else {
  Say 'Next: run this again with -Install, or point config.json at the executable above.' 'Yellow'
}
Say ''
