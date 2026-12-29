<#
.SYNOPSIS
  Runs the test suites on the x86 machine, all at once, and brings their
  results back.

.DESCRIPTION
  The suite helpers are built here (fpc322-win64, x64; with the define
  LANDRIXXML_CHECK_SIGNATURES, except for bench) and run on the x86
  machine (SSH alias ai-rtx5090, Windows 11, 32 threads, Python 3 for all
  users; see CLAUDE.md) natively instead of in the x86 emulator of this ARM
  machine, each suite in its own SSH session at the same time.

  The work tree there, D:\AI-Work\landrix-xml-suites, keeps only the suites
  the runners downloaded (tests/data/*-suite, pinned and SHA-256 checked):
  everything else there is deleted before each call (also the results and
  baselines of the last one), then every tracked file (tests/data/local
  only with crosscheck -Local, see there) and the helpers are sent. One call at a time, here (the
  folder build/x86-suites/local.lock) and there (suites.lock; remove it by
  hand after a crash, once no runner of that call runs any more).

  What comes back into build/ here, as from a local run: QT3 and QT4
  build/qt3/results-<profile>.txt and sets-<profile>.txt, XSLT
  build/xslt-tests/results.txt and sets.txt, XSTS build/xsts/results.txt,
  KoSIT build/kosit/results.txt, cross-check build/xslt-crosscheck/<config>
  (each configuration's folder here is replaced by the one from there, so
  --keep-reference of a later local run would reuse report inputs that
  name the documents' paths there: run it locally without it first); the
  console output of every suite (also xmlconf, which writes no file) is in
  build/x86-suites/<suite>.log (stderr in <suite>.log.err).
  -UpdateBaseline passes --update-baseline (QT3, QT4, XSLT, XSTS) and brings back the baseline of each suite that ended with exit
  code 0, to be reviewed and committed like a local update; under the load
  of seven suites at once a timing-dependent case can drop out, so run an
  updated suite once more alone before committing its baseline.

  Suites: qt3 (XPath 2.0 profile), qt3-saxon, qt4 (XPath 4.0), xslt, xsts,
  kosit, xmlconf.

  crosscheck (not in the default list) runs tools/xslt-crosscheck.py there
  with -Config (default all) and the Java of D:\AI-Work\jdk-21.0.6+7 and
  the KoSIT validator jar D:\AI-Work\validator-1.6.3-standalone.jar
  (outside the work tree; the first call copies it from -Jar after
  checking its SHA-256 against tests/data/saxon-oracle.txt, and the
  cross-check checks it again there). The documents are those the
  cross-check downloads and makes there; -Local (with -Config zugferd or
  all) also sends the ZUGFeRD files of tests/data/local/zugferd (*.xml)
  and passes --local. Their copies there (tests\data\local, the local/
  and renamed-local/ folders of build\xslt-crosscheck and the tar
  files) are deleted at the end of the call, also after an error; the
  cross-check prints only names and verdicts of these files.

  rules (not in the default list) runs tools/rules-crosscheck.py there with
  the same Java and jar: the rule sets of phive-rules (downloaded there
  into tests\data\phive-suite) with Saxon and with the helper. Back comes
  build/rules-crosscheck/results.txt; to look at a difference, run the
  tool here with --filter.

  bench (not in the default list, and only alone: the times need an idle
  machine) runs tools/bench.py there with the stored times of that machine
  in D:\AI-Work\landrix-xml-bench-times.json (outside the work tree, so
  they survive the cleaning); -UpdateBaseline passes --update. Its result
  is the console output in build/x86-suites/bench.log.

.EXAMPLE
  ./tools/x86-suites.ps1                       # every suite
  ./tools/x86-suites.ps1 xslt,qt3-saxon
  ./tools/x86-suites.ps1 xslt -UpdateBaseline
  ./tools/x86-suites.ps1 crosscheck -Config xrechnung
  ./tools/x86-suites.ps1 crosscheck -Local     # also tests/data/local/zugferd
  ./tools/x86-suites.ps1 crosscheck -Jar D:/path/validator-1.6.3-standalone.jar   # first call
  ./tools/x86-suites.ps1 rules
  ./tools/x86-suites.ps1 bench
#>
param(
  [string[]]$Suites = @('qt3', 'qt3-saxon', 'qt4', 'xslt', 'xsts', 'kosit', 'xmlconf'),
  [switch]$NoBuild,
  [switch]$UpdateBaseline,
  [int]$Sets = 25,
  [ValidateSet('xrechnung', 'bis', 'zugferd', 'all')]
  [string]$Config = 'all',
  [string]$Jar = '',
  [switch]$Local
)

$ErrorActionPreference = 'Stop'
# ValidateSet ignores case; the Python runner does not
$Config = $Config.ToLowerInvariant()
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$X86Host = 'ai-rtx5090'
$Tree = 'D:\AI-Work\landrix-xml-suites'
$Toolchain = 'fpc322-win64'
$Ssh = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=15', '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=8')
$Threads = 30
$RemoteJava = 'D:\AI-Work\jdk-21.0.6+7\bin\java.exe'
$JarName = 'validator-1.6.3-standalone.jar'
$RemoteJar = "D:\AI-Work\$JarName"

# suite -> helper program, runner command line, files that come back
$Known = [ordered]@{
  'qt3'       = @{ Helper = 'LandrixXmlQt3'; Args = 'tools\run-qt3.py --profile xpath20'; Jobs = $true; SetsOption = $true
                   Back = @('build/qt3/results-xpath20.txt', 'build/qt3/sets-xpath20.txt'); Baseline = 'tests/data/qt3-baseline.txt' }
  'qt3-saxon' = @{ Helper = 'LandrixXmlQt3'; Args = 'tools\run-qt3.py --profile saxon'; Jobs = $true; SetsOption = $true
                   Back = @('build/qt3/results-saxon.txt', 'build/qt3/sets-saxon.txt'); Baseline = 'tests/data/qt3-baseline-saxon.txt' }
  'qt4'       = @{ Helper = 'LandrixXmlQt3'; Args = 'tools\run-qt3.py --profile xpath40'; Jobs = $true; SetsOption = $true
                   Back = @('build/qt3/results-xpath40.txt', 'build/qt3/sets-xpath40.txt'); Baseline = 'tests/data/qt4-baseline.txt' }
  'xslt'      = @{ Helper = 'LandrixXmlXsltSuite'; Args = 'tools\run-xslt-tests.py'; Jobs = $true; SetsOption = $true
                   Back = @('build/xslt-tests/results.txt', 'build/xslt-tests/sets.txt'); Baseline = 'tests/data/xslt-baseline.txt' }
  'xsts'      = @{ Helper = 'LandrixXmlXsts'; Args = 'tools\run-xsts.py'; Jobs = $true; SetsOption = $false
                   Back = @('build/xsts/results.txt'); Baseline = 'tests/data/xsts-baseline.txt' }
  'kosit'     = @{ Helper = 'LandrixXmlKosit'; Args = 'tools\run-kosit-suite.py'; Jobs = $false; SetsOption = $false
                   Back = @('build/kosit/results.txt'); Baseline = $null }
  'xmlconf'   = @{ Helper = 'LandrixXmlConformance'; Args = 'tools\run-xmlconf.py'; Jobs = $false; SetsOption = $false
                   Back = @(); Baseline = $null }
  'crosscheck' = @{ Helper = 'LandrixXmlXsltRun'
                   Args = "tools\xslt-crosscheck.py --config $Config --java $RemoteJava --jar $RemoteJar"; Jobs = $true
                   SetsOption = $false; Back = @('build/xslt-crosscheck'); Baseline = $null
                   # each job a Saxon JVM (the validator besides): fewer than threads
                   MaxJobs = 12 }
  'rules'     = @{ Helper = 'LandrixXmlXsltRun'
                   Args = "tools\rules-crosscheck.py --java $RemoteJava --jar $RemoteJar"; Jobs = $true
                   SetsOption = $false; Back = @('build/rules-crosscheck/results.txt'); Baseline = $null }
  'bench'     = @{ Helper = @('LandrixXmlPerf', 'LandrixXmlQt3', 'LandrixXmlXsltRun', 'LandrixXmlKosit')
                   Args = 'tools\bench.py --times D:\AI-Work\landrix-xml-bench-times.json'; Jobs = $false
                   SetsOption = $false; Back = @(); Baseline = $null; Build = $true }
}

$list = @()
foreach ($s in ($Suites -join ',').Split(',')) {
  $s = $s.Trim().ToLowerInvariant()
  if ($s -eq '') { continue }
  if (-not $Known.Contains($s)) { throw "unknown suite '$s' (known: $($Known.Keys -join ', '))" }
  if ($list -notcontains $s) { $list += $s }
}
if ($list.Count -eq 0) { throw 'no suite' }
if ($list -contains 'bench' -and $list.Count -gt 1) { throw 'bench runs alone (other suites would slow it down)' }
if ($Local) {
  if ($list -notcontains 'crosscheck') { throw '-Local is only for the suite crosscheck' }
  if ($Config -notin @('zugferd', 'all')) { throw '-Local needs -Config zugferd or all (only the ZUGFeRD configuration reads local files)' }
  if (-not (Test-Path -LiteralPath 'tests/data/local/zugferd' -PathType Container)) { throw '-Local: tests/data/local/zugferd missing' }
}

# remote commands go through cmd; an error on stderr must not end the script
function Invoke-Remote([string]$Command) {
  $saved = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & ssh.exe -n @Ssh $X86Host $Command 2>&1 | Where-Object { "$_" -notmatch '^\*\*' } | ForEach-Object { Write-Host "  $_" }
    return $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $saved
  }
}

$out = 'build/x86-suites'
New-Item -ItemType Directory -Force $out | Out-Null
# one call per checkout: the helpers are built into one folder
$localLock = "$out/local.lock"
try {
  New-Item -ItemType Directory $localLock -ErrorAction Stop | Out-Null
} catch {
  throw "$localLock exists: another x86-suites.ps1 call runs in this checkout, or remove the folder after a crash"
}

$id = "$(Get-Date -Format 'yyyyMMdd-HHmmss')-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$tarList = "$out/send-$id.txt"
$tar = "$out/send-$id.tar"
$clean = "$out/clean-$id.cmd"
$back = "$out/back-$id.tar"
$locked = $false
$failed = $false
$codes = [ordered]@{}
$procs = @()
$sw = [Diagnostics.Stopwatch]::StartNew()
try {
  # the helpers, built here
  $helpers = @($list | ForEach-Object { $Known[$_].Helper } | Select-Object -Unique)
  if (-not $NoBuild) {
    # the suites run with the signature check of the built-in functions;
    # bench measures the helpers as a consumer builds them
    $defines = if ($list -contains 'bench') { @() } else { @('LANDRIXXML_CHECK_SIGNATURES') }
    foreach ($h in $helpers) {
      $buildOut = @(& "$PSScriptRoot/build.ps1" $Toolchain -Program "tests/$h.dpr" -NoRun -Define $defines 6>&1 | ForEach-Object { "$_" })
      if ($LASTEXITCODE -ne 0) {
        $buildOut | ForEach-Object { Write-Host "  $_" }
        throw "building $h failed"
      }
    }
  }
  foreach ($h in $helpers) {
    if (-not (Test-Path "build/$Toolchain/$h.exe")) { throw "build/$Toolchain/$h.exe missing" }
    # with -NoBuild: the helpers must have been built as this call builds them
    $defs = "build/$Toolchain/$h.defines"
    $checked = (Test-Path $defs) -and (@(Get-Content $defs) -contains 'LANDRIXXML_CHECK_SIGNATURES')
    if ($checked -ne ($list -notcontains 'bench')) {
      throw "build/$Toolchain/$h.exe was built $(if ($checked) { 'with' } else { 'without' }) LANDRIXXML_CHECK_SIGNATURES; build it again (without -NoBuild)"
    }
  }

  $files = @(git -c core.quotepath=off ls-files)
  if ($LASTEXITCODE -ne 0) { throw 'git ls-files failed' }
  $files = @($files | Where-Object { ($_ -notlike 'tests/data/local/*') -and (Test-Path -LiteralPath $_ -PathType Leaf) })
  if ($Local) {
    # the confidential ZUGFeRD files: only the ones the cross-check reads
    $localFiles = @(Get-ChildItem -LiteralPath 'tests/data/local/zugferd' -File -Filter '*.xml' |
      ForEach-Object { "tests/data/local/zugferd/$($_.Name)" })
    if ($localFiles.Count -eq 0) { throw '-Local: no *.xml in tests/data/local/zugferd' }
    $files += $localFiles
    Write-Host "sending $($localFiles.Count) local ZUGFeRD files" -ForegroundColor Cyan
  }
  $files += @($helpers | ForEach-Object { "build/$Toolchain/$_.exe" })
  [IO.File]::WriteAllLines((Join-Path $Root $tarList), [string[]]$files)
  & tar.exe --no-recursion -cf $tar -T $tarList | Out-Host
  if ($LASTEXITCODE -ne 0) { throw 'tar failed' }

  # the lock: an existing folder and a failed connection differ
  $code = Invoke-Remote "if not exist $Tree mkdir $Tree"
  if ($code -ne 0) { throw "ssh to $X86Host failed (exit code $code)" }
  $code = Invoke-Remote "mkdir $Tree\suites.lock"
  if ($code -eq 255) { throw "ssh to $X86Host failed (exit code 255)" }
  if ($code -ne 0) {
    throw "$Tree\suites.lock exists on ${X86Host}: another run is active, or remove the folder after a crash"
  }
  $locked = $true

  # the validator jar of the cross-checks, outside the work tree: copied
  # once, after checking it here (the cross-check checks it there again)
  if ($list -contains 'crosscheck' -or $list -contains 'rules') {
    $code = Invoke-Remote "if exist $RemoteJar (exit 0) else (exit 3)"
    if ($code -eq 3) {
      if ($Jar -eq '' -or -not (Test-Path -LiteralPath $Jar -PathType Leaf)) {
        throw "$RemoteJar missing on ${X86Host}: pass -Jar PATH\$JarName once"
      }
      $digest = (Get-FileHash -Algorithm SHA256 -LiteralPath $Jar).Hash.ToLowerInvariant()
      $pinned = @(Get-Content tests/data/saxon-oracle.txt | Where-Object { $_ -match "^[0-9a-f]{64} $([regex]::Escape($JarName)) " } |
        ForEach-Object { $_.Split(' ')[0] })
      if ($pinned -notcontains $digest) { throw "$Jar (sha256 $digest) is not the $JarName of tests/data/saxon-oracle.txt" }
      & scp.exe -q @Ssh $Jar "${X86Host}:$($RemoteJar -replace '\\', '/').part" | Out-Host
      if ($LASTEXITCODE -ne 0) { throw 'scp failed' }
      if ((Invoke-Remote "move /y $RemoteJar.part $RemoteJar >nul") -ne 0) { throw "could not store $RemoteJar" }
      Write-Host "copied $JarName to $X86Host" -ForegroundColor Cyan
    } elseif ($code -ne 0) {
      throw "ssh to $X86Host failed (exit code $code)"
    }
  }

  # everything there except the lock and the downloaded suites goes: no
  # result, baseline or file of an earlier call survives (a batch file
  # outside the tree, so it does not delete itself)
  $cleanCmd = @(
    '@echo off',
    "cd /d $Tree || exit /b 1",
    'for /d %%d in (*) do if /i not "%%d"=="tests" if /i not "%%d"=="suites.lock" rmdir /s /q "%%d"',
    'del /q /a * 2>nul',
    'if exist tests (',
    '  for /d %%d in (tests\*) do if /i not "%%d"=="tests\data" rmdir /s /q "%%d"',
    '  del /q /a tests\* 2>nul',
    ')',
    'if exist tests\data (',
    '  for /d %%d in (tests\data\*) do (echo %%~nxd| findstr /r /c:"-suite$" >nul || rmdir /s /q "%%d")',
    '  del /q /a tests\data\* 2>nul',
    ')',
    'exit /b 0')
  [IO.File]::WriteAllLines((Join-Path $Root $clean), [string[]]$cleanCmd)
  & scp.exe -q @Ssh $clean "${X86Host}:D:/AI-Work/landrix-xml-suites-clean.cmd" | Out-Host
  if ($LASTEXITCODE -ne 0) { throw 'scp failed' }
  if ((Invoke-Remote "D:\AI-Work\landrix-xml-suites-clean.cmd && del D:\AI-Work\landrix-xml-suites-clean.cmd") -ne 0) {
    throw 'cleaning the work tree failed'
  }
  & scp.exe -q @Ssh $tar "${X86Host}:$($Tree -replace '\\', '/')/send.tar" | Out-Host
  if ($LASTEXITCODE -ne 0) { throw 'scp failed' }
  if ((Invoke-Remote "cd /d $Tree && tar -xf send.tar && del send.tar") -ne 0) { throw 'unpacking failed' }
  Write-Host ("sent ({0:N1} min); running {1}" -f $sw.Elapsed.TotalMinutes, ($list -join ', ')) -ForegroundColor Cyan

  # both QT3 profiles read one suite: it is downloaded once before they
  # start (a run whose filter finds no test set stops after that), and it
  # must be complete then
  if ($list -contains 'qt3' -and $list -contains 'qt3-saxon') {
    Invoke-Remote "cd /d $Tree && python tools\run-qt3.py --filter no-such-test-set --exe build\$Toolchain\LandrixXmlQt3.exe" | Out-Null
    $catalog = Invoke-Remote "cd /d $Tree & (for /d %d in (tests\data\qt3-suite\qt3tests-*) do @if exist %d\catalog.xml exit 0) & exit 1"
    if ($catalog -ne 0) { throw 'the QT3 suite could not be downloaded' }
  }
  # the cross-check and kosit read the KoSIT suite: downloaded once before
  # they start (a filter that matches no document downloads everything and
  # makes the generated documents, which the run makes again; no --local)
  if ($list -contains 'crosscheck' -and $list -contains 'kosit') {
    Invoke-Remote "cd /d $Tree && python $($Known['crosscheck'].Args) --filter no-such-document --exe build\$Toolchain\LandrixXmlXsltRun.exe" | Out-Null
    $stamps = Invoke-Remote "cd /d $Tree && (if exist tests\data\kosit-suite\testsuite\.sha256 if exist tests\data\kosit-suite\configuration\.sha256 exit 0) & exit 1"
    if ($stamps -ne 0) { throw 'the KoSIT suite could not be downloaded' }
  }

  # every suite at once, the threads shared out
  $parallel = @($list | Where-Object { $Known[$_].Jobs }).Count
  $perSuite = [Math]::Max(2, [Math]::Floor($Threads / [Math]::Max(1, $parallel)))
  foreach ($s in $list) {
    $k = $Known[$s]
    if ($k.Build) {
      $cmd = "cd /d $Tree && python $($k.Args) --build build\$Toolchain"
      if ($UpdateBaseline) { $cmd += ' --update' }
    } else {
      $cmd = "cd /d $Tree && python $($k.Args) --exe build\$Toolchain\$($k.Helper).exe"
    }
    if ($s -eq 'crosscheck' -and $Local) { $cmd += ' --local' }
    if ($k.Jobs) { $cmd += " --jobs $(if ($k.MaxJobs) { [Math]::Min($perSuite, $k.MaxJobs) } else { $perSuite })" }
    if ($k.SetsOption -and $Sets -gt 0) { $cmd += " --sets $Sets" }
    if ($UpdateBaseline -and $k.Baseline) { $cmd += ' --update-baseline' }
    $log = Join-Path $Root "$out/$s.log"
    Remove-Item -Force -ErrorAction SilentlyContinue $log, "$log.err"
    $argList = @('-n') + $Ssh + @($X86Host, "`"$cmd`"")
    $p = Start-Process -FilePath 'ssh.exe' -ArgumentList $argList -NoNewWindow -PassThru `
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
    if (Test-Path $job.Log) { Get-Content $job.Log | Select-Object -Last 40 | ForEach-Object { Write-Host "  $_" } }
    if ((Test-Path "$($job.Log).err") -and (Get-Item "$($job.Log).err").Length -gt 0) {
      Get-Content "$($job.Log).err" | Where-Object { $_ -notmatch '^\*\*' } | Select-Object -Last 20 | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    }
    if ($code -ne 0) { $failed = $true }
  }

  # the result files (written in this call: the tree was cleaned) and the
  # baselines of the suites that ended with exit code 0
  $wanted = @()
  foreach ($s in $list) {
    $wanted += $Known[$s].Back
    if ($UpdateBaseline -and $Known[$s].Baseline -and $codes[$s] -eq 0) { $wanted += $Known[$s].Baseline }
  }
  $wanted = @($wanted | Select-Object -Unique)
  if ($wanted.Count -gt 0) {
    $names = ($wanted | ForEach-Object { $_ -replace '/', '\' }) -join ' '
    # only the files that exist (a suite that stopped early wrote none);
    # exit code 3: nothing to fetch
    $collect = "cd /d $Tree && (if exist back.tar del back.tar) && (for %f in ($names) do @if exist %f echo %f) > back.txt " +
      "&& (for %s in (back.txt) do @if %~zs==0 exit 3) && tar -czf back.tar -T back.txt"
    $code = Invoke-Remote $collect
    if ($code -eq 0) {
      & scp.exe -q @Ssh "${X86Host}:$($Tree -replace '\\', '/')/back.tar" $back | Out-Host
      if ($LASTEXITCODE -ne 0) { throw 'fetching the results failed' }
      # the cross-check's configuration folders are replaced, not merged
      # with those of an earlier local run
      $entries = @(& tar.exe -tf $back)
      if ($LASTEXITCODE -ne 0) { throw 'reading the results failed' }
      foreach ($c in @(if ($Config -eq 'all') { 'xrechnung', 'bis', 'zugferd' } else { $Config })) {
        if ($list -contains 'crosscheck' -and ($entries | Where-Object { ($_ -replace '\\', '/') -like "build/xslt-crosscheck/$c/*" })) {
          Remove-Item -Recurse -Force -ErrorAction SilentlyContinue "build/xslt-crosscheck/$c"
        }
      }
      & tar.exe -xf $back | Out-Host
      if ($LASTEXITCODE -ne 0) { throw 'unpacking the results failed' }
    } elseif ($code -ne 3) {
      throw 'collecting the results failed'
    }
  }
} catch {
  Write-Host "  $_" -ForegroundColor Red
  $failed = $true
} finally {
  # suites started before an error keep using the tree: wait for them
  foreach ($job in $procs) {
    if (-not $job.Proc.HasExited) { $job.Proc.WaitForExit() }
  }
  # the copies of the confidential files there go before the lock
  if ($locked -and $Local) {
    $wipe = "cd /d $Tree && (if exist tests\data\local rmdir /s /q tests\data\local) & " +
      "(if exist send.tar del /q send.tar) & (if exist back.tar del /q back.tar) & " +
      "(for /d %c in (build\xslt-crosscheck\*) do @((if exist %c\local rmdir /s /q %c\local) & " +
      "(if exist %c\renamed-local rmdir /s /q %c\renamed-local))) & " +
      "(if exist tests\data\local exit 1) & (if exist send.tar exit 1) & (if exist back.tar exit 1) & (for /d %c in (build\xslt-crosscheck\*) do @((if exist %c\local exit 1) & " +
      "(if exist %c\renamed-local exit 1))) & exit 0"
    if ((Invoke-Remote $wipe) -ne 0) {
      Write-Host "  could not delete the local files in $Tree on $X86Host (tests\data\local, build\xslt-crosscheck\*\local and *\renamed-local, send.tar, back.tar): remove them by hand" -ForegroundColor Red
      $failed = $true
    } else {
      Write-Host "deleted the local files on $X86Host" -ForegroundColor Cyan
    }
  }
  if ($locked -and (Invoke-Remote "rmdir $Tree\suites.lock") -ne 0) {
    Write-Host "  could not remove $Tree\suites.lock on $X86Host" -ForegroundColor Red
    $failed = $true
  }
  Remove-Item -Force -ErrorAction SilentlyContinue $tar, $tarList, $back, $clean
  Remove-Item -Force -Recurse -ErrorAction SilentlyContinue $localLock
}

Write-Host ''
Write-Host ("Summary ({0:N1} min)" -f $sw.Elapsed.TotalMinutes) -ForegroundColor Cyan
foreach ($s in $list) {
  $state = if (-not $codes.Contains($s)) { 'NOT RUN' } elseif ($codes[$s] -eq 0) { 'OK' } else { 'FAILED' }
  '{0,-11} {1}' -f $s, $state | Write-Host
}
if ($UpdateBaseline -and $list -notcontains 'bench') { Write-Host 'baselines: see git diff tests/data/*baseline*' }
if ($failed) { exit 1 } else { exit 0 }
