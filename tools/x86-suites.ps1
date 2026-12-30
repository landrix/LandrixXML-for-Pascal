<#
.SYNOPSIS
  Runs the test suites on this machine, all at once.

.DESCRIPTION
  The suite helpers are built (fpc322-win64, x64; with the define
  LANDRIXXML_CHECK_SIGNATURES, except for bench) and copied to
  build/x86-suites/bin, so a later build does not touch the helpers of a
  running suite. Then each suite runs in its own process at the same time
  and they share the processors (written for an x86 machine with 32
  threads; -Threads, default all but 2, is shared out among the suites that
  take --jobs, at least 2 each; kosit and xmlconf run beside them). One
  call at a time (the folder build/x86-suites/local.lock; remove it by
  hand after a crash, once no runner of that call runs any more).

  The runners download their suites on the first use (tests/data/*-suite,
  pinned and SHA-256 checked) and write their results as usual: QT3 and
  QT4 build/qt3/results-<profile>.txt and sets-<profile>.txt, XSLT
  build/xslt-tests/results.txt and sets.txt, XSTS build/xsts/results.txt,
  KoSIT build/kosit/results.txt, cross-check build/xslt-crosscheck/<config>;
  the console output of every suite (also xmlconf, which writes no file) is
  in build/x86-suites/<suite>.log (stderr in <suite>.log.err).
  -UpdateBaseline passes --update-baseline (QT3, QT4, XSLT, XSTS): the
  baselines in tests/data change, to be reviewed and committed; under the
  load of all suites at once a timing-dependent case can drop out, so run
  an updated suite once more alone before committing its baseline.

  Suites: qt3 (XPath 2.0 profile), qt3-saxon, qt4 (XPath 4.0), xslt, xslt40, xsts,
  kosit, xmlconf.

  crosscheck (not in the default list) runs tools/xslt-crosscheck.py with
  -Config (default all) and -Java and -Jar (the KoSIT validator jar, checked
  against tests/data/saxon-oracle.txt by the tool). -Local (with -Config
  zugferd or all) also reads the ZUGFeRD files of tests/data/local/zugferd;
  the cross-check prints only names and verdicts of these files.

  rules (not in the default list) runs tools/rules-crosscheck.py with the
  same Java and jar: the rule sets of phive-rules (downloaded into
  tests/data/phive-suite) with Saxon and with the helper; result
  build/rules-crosscheck/results.txt. To look at a difference, run the tool
  with --filter.

  bench (not in the default list, and only alone: the times need an idle
  machine) runs tools/bench.py with the times stored in -Times
  (default D:\AI-Work\landrix-xml-bench-times.json); -UpdateBaseline passes
  --update. Its result is the console output in build/x86-suites/bench.log.

.EXAMPLE
  ./tools/x86-suites.ps1                       # every suite
  ./tools/x86-suites.ps1 xslt,qt3-saxon
  ./tools/x86-suites.ps1 xslt -UpdateBaseline
  ./tools/x86-suites.ps1 crosscheck -Config xrechnung
  ./tools/x86-suites.ps1 crosscheck -Local     # also tests/data/local/zugferd
  ./tools/x86-suites.ps1 rules
  ./tools/x86-suites.ps1 bench
#>
param(
  [string[]]$Suites = @('qt3', 'qt3-saxon', 'qt4', 'xslt', 'xslt40', 'xsts', 'kosit', 'xmlconf'),
  [switch]$NoBuild,
  [switch]$UpdateBaseline,
  [int]$Sets = 25,
  [ValidateSet('xrechnung', 'bis', 'zugferd', 'all')]
  [string]$Config = 'all',
  [string]$Java = 'D:\Bin\jdk-21.0.6+7\bin\java.exe',
  [string]$Jar = '',
  [string]$Times = 'D:\AI-Work\landrix-xml-bench-times.json',
  [int]$Threads = 0,
  [switch]$Local
)

$ErrorActionPreference = 'Stop'
# ValidateSet ignores case; the Python runner does not
$Config = $Config.ToLowerInvariant()
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$Toolchain = 'fpc322-win64'
if ($Threads -le 0) { $Threads = [Math]::Max(2, [Environment]::ProcessorCount - 2) }
if ($Jar -eq '') { $Jar = Join-Path $Root '.work\tools\validator-1.6.3-standalone.jar' }
$Saxon = "--java `"$Java`" --jar `"$Jar`""

# suite -> helper program, runner command line
$Known = [ordered]@{
  'qt3'       = @{ Helper = 'LandrixXmlQt3'; Args = 'tools/run-qt3.py --profile xpath20'; Jobs = $true; SetsOption = $true; Baseline = $true }
  'qt3-saxon' = @{ Helper = 'LandrixXmlQt3'; Args = 'tools/run-qt3.py --profile saxon'; Jobs = $true; SetsOption = $true; Baseline = $true }
  'qt4'       = @{ Helper = 'LandrixXmlQt3'; Args = 'tools/run-qt3.py --profile xpath40'; Jobs = $true; SetsOption = $true; Baseline = $true }
  'xslt'      = @{ Helper = 'LandrixXmlXsltSuite'; Args = 'tools/run-xslt-tests.py'; Jobs = $true; SetsOption = $true; Baseline = $true }
  'xslt40'    = @{ Helper = 'LandrixXmlXsltSuite'; Args = 'tools/run-xslt-tests.py --profile xslt40'; Jobs = $true; SetsOption = $true; Baseline = $true }
  'xsts'      = @{ Helper = 'LandrixXmlXsts'; Args = 'tools/run-xsts.py'; Jobs = $true; Baseline = $true }
  'kosit'     = @{ Helper = 'LandrixXmlKosit'; Args = 'tools/run-kosit-suite.py' }
  'xmlconf'   = @{ Helper = 'LandrixXmlConformance'; Args = 'tools/run-xmlconf.py' }
  # each job a Saxon JVM (the validator besides): fewer than threads
  'crosscheck' = @{ Helper = 'LandrixXmlXsltRun'; Args = "tools/xslt-crosscheck.py --config $Config $Saxon"; Jobs = $true; MaxJobs = 12; Java = $true }
  'rules'     = @{ Helper = 'LandrixXmlXsltRun'; Args = "tools/rules-crosscheck.py $Saxon"; Jobs = $true; Java = $true }
  'bench'     = @{ Helper = @('LandrixXmlPerf', 'LandrixXmlQt3', 'LandrixXmlXsltRun', 'LandrixXmlKosit')
                   Args = "tools/bench.py --times `"$Times`"" }
}

$list = @()
foreach ($s in ($Suites -join ',').Split(',')) {
  $s = $s.Trim().ToLowerInvariant()
  if ($s -eq '') { continue }
  if (-not $Known.Contains($s)) { throw "unknown suite '$s' (known: $($Known.Keys -join ', '))" }
  if ($list -notcontains $s) { $list += $s }
}
if ($list.Count -eq 0) { throw 'no suite' }
$bench = $list -contains 'bench'
if ($bench -and $list.Count -gt 1) { throw 'bench runs alone (other suites would slow it down)' }
if ($Local) {
  if ($list -notcontains 'crosscheck') { throw '-Local is only for the suite crosscheck' }
  if ($Config -notin @('zugferd', 'all')) { throw '-Local needs -Config zugferd or all (only the ZUGFeRD configuration reads local files)' }
  if (-not (Test-Path -LiteralPath 'tests/data/local/zugferd' -PathType Container)) { throw '-Local: tests/data/local/zugferd missing' }
}
if (@($list | Where-Object { $Known[$_].Java }).Count -gt 0) {
  foreach ($f in @($Java, $Jar)) {
    if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw "$f missing (-Java, -Jar)" }
  }
}

$out = 'build/x86-suites'
New-Item -ItemType Directory -Force $out | Out-Null
# one call per checkout: the helpers are built into one folder
$lock = "$out/local.lock"
try {
  New-Item -ItemType Directory $lock -ErrorAction Stop | Out-Null
} catch {
  throw "$lock exists: another x86-suites.ps1 call runs in this checkout, or remove the folder after a crash"
}

$failed = $false
$codes = [ordered]@{}
$procs = @()
$sw = [Diagnostics.Stopwatch]::StartNew()
try {
  $helpers = @($list | ForEach-Object { $Known[$_].Helper } | Select-Object -Unique)
  if (-not $NoBuild) {
    # the suites run with the signature check of the built-in functions;
    # bench measures the helpers as a consumer builds them
    $defines = if ($bench) { @() } else { @('LANDRIXXML_CHECK_SIGNATURES') }
    foreach ($h in $helpers) {
      $buildOut = @(& "$PSScriptRoot/build.ps1" $Toolchain -Program "tests/$h.dpr" -NoRun -Define $defines 6>&1 | ForEach-Object { "$_" })
      if ($LASTEXITCODE -ne 0) {
        $buildOut | ForEach-Object { Write-Host "  $_" }
        throw "building $h failed"
      }
    }
  }
  $bin = "$out/bin"
  New-Item -ItemType Directory -Force $bin | Out-Null
  foreach ($h in $helpers) {
    if (-not (Test-Path "build/$Toolchain/$h.exe")) { throw "build/$Toolchain/$h.exe missing" }
    # with -NoBuild: the helpers must have been built as this call builds them
    $defs = "build/$Toolchain/$h.defines"
    $checked = (Test-Path $defs) -and (@(Get-Content $defs) -contains 'LANDRIXXML_CHECK_SIGNATURES')
    if ($checked -eq $bench) {
      throw "build/$Toolchain/$h.exe was built $(if ($checked) { 'with' } else { 'without' }) LANDRIXXML_CHECK_SIGNATURES; build it again (without -NoBuild)"
    }
    if (-not $bench) { Copy-Item -Force "build/$Toolchain/$h.exe", $defs $bin }
  }
  Write-Host ("helpers ready ({0:N1} min); running {1}" -f $sw.Elapsed.TotalMinutes, ($list -join ', ')) -ForegroundColor Cyan

  # suites that share a download folder: downloaded once before they start.
  # The runner itself decides whether its pinned version is there; a filter
  # that matches nothing stops after the download, and the message about it
  # shows that the download is complete.
  if ($list -contains 'qt3' -and $list -contains 'qt3-saxon') {
    $o = @(& python tools/run-qt3.py --filter no-such-test-set --exe "$bin/LandrixXmlQt3.exe" 2>&1 | ForEach-Object { "$_" })
    if (-not ($o -match 'matches no case')) { $o | Write-Host; throw 'the QT3 suite could not be downloaded' }
  }
  if ($list -contains 'crosscheck' -and $list -contains 'kosit') {
    $o = @(& python tools/xslt-crosscheck.py --config $Config --java $Java --jar $Jar --filter no-such-document --exe "$bin/LandrixXmlXsltRun.exe" 2>&1 | ForEach-Object { "$_" })
    if (-not ($o -match 'no document matches the filter')) { $o | Write-Host; throw 'the KoSIT suite could not be downloaded' }
  }

  # every suite at once, the threads shared out
  $parallel = @($list | Where-Object { $Known[$_].Jobs }).Count
  $perSuite = [Math]::Max(2, [Math]::Floor($Threads / [Math]::Max(1, $parallel)))
  foreach ($s in $list) {
    $k = $Known[$s]
    $cmd = $k.Args
    if ($bench) {
      $cmd += " --build build/$Toolchain"
      if ($UpdateBaseline) { $cmd += ' --update' }
    } else {
      $cmd += " --exe $bin/$($k.Helper).exe"
    }
    if ($s -eq 'crosscheck' -and $Local) { $cmd += ' --local' }
    if ($k.Jobs) { $cmd += " --jobs $(if ($k.MaxJobs) { [Math]::Min($perSuite, $k.MaxJobs) } else { $perSuite })" }
    if ($k.SetsOption -and $Sets -gt 0) { $cmd += " --sets $Sets" }
    if ($UpdateBaseline -and $k.Baseline) { $cmd += ' --update-baseline' }
    $log = Join-Path $Root "$out/$s.log"
    Remove-Item -Force -ErrorAction SilentlyContinue $log, "$log.err"
    $p = Start-Process -FilePath 'python' -ArgumentList $cmd -NoNewWindow -PassThru `
      -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $p.Handle  # keeps the exit code readable after the process ends
    $procs += @{ Name = $s; Proc = $p; Log = $log; Start = Get-Date }
  }
  foreach ($job in $procs) {
    $job.Proc.WaitForExit()
    $code = $job.Proc.ExitCode
    if ($null -eq $code) { $code = 1 }
    $codes[$job.Name] = $code
    Write-Host ("=== {0} (exit code {1}, {2:N1} min) ===" -f $job.Name, $code, ($job.Proc.ExitTime - $job.Start).TotalMinutes) -ForegroundColor Cyan
    Get-Content $job.Log | Select-Object -Last 40 | ForEach-Object { Write-Host "  $_" }
    Get-Content "$($job.Log).err" | Select-Object -Last 20 | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    if ($code -ne 0) { $failed = $true }
  }
} catch {
  Write-Host "  $_" -ForegroundColor Red
  $failed = $true
} finally {
  # suites started before an error keep running: wait for them
  foreach ($job in $procs) {
    if (-not $job.Proc.HasExited) { $job.Proc.WaitForExit() }
  }
  Remove-Item -Force -Recurse -ErrorAction SilentlyContinue $lock
}

Write-Host ''
Write-Host ("Summary ({0:N1} min)" -f $sw.Elapsed.TotalMinutes) -ForegroundColor Cyan
foreach ($s in $list) {
  $state = if (-not $codes.Contains($s)) { 'NOT RUN' } elseif ($codes[$s] -eq 0) { 'OK' } else { 'FAILED' }
  '{0,-11} {1}' -f $s, $state | Write-Host
}
if ($UpdateBaseline -and -not $bench) { Write-Host 'baselines: see git diff tests/data/*baseline*' }
if ($failed) { exit 1 } else { exit 0 }
