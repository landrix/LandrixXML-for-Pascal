<#
.SYNOPSIS
  Builds and runs the LandrixXml test runner with one or more local toolchains.

.DESCRIPTION
  Every toolchain writes to build/<toolchain>/ so compiled units never mix.
  Compiler warnings, hints and notes that point into this repository count as
  failures (target: zero on all compilers). Exit code 0 = everything green.

  Toolchain names:
    fpc322-linux fpc324-linux fpc331-linux   FPC under WSL (aarch64-linux)
    fpc322-win32 fpc322-win64 fpc331-winarm  FPC on Windows
    d6 d7                                    Delphi 6 / Delphi 7 (Win32)
    d13-win32 d13-win64                      Delphi 13
    d13-osxarm64                             Delphi 13 macOS ARM64 (LLVM back end),
                                             compile only: every unit under source/
                                             and tests/ is compiled, nothing is
                                             linked or run (no macOS SDK imported)
    mac                                      FPC 3.2.4 on the Mac via SSH
    x86                                      runs the Win32 runners d6, d6-checked,
                                             d7 and fpc322-win32 (built in this call
                                             or before) on real x86 hardware: x87
                                             results are not reliable in the x86
                                             emulator here; the x86 machine must
                                             answer
  Append "-checked" to any local toolchain (e.g. fpc322-linux-checked,
  d6-checked) to build with overflow and range checking, as consuming
  projects may do in debug builds, and with LANDRIXXML_CHECK_SIGNATURES
  (after every built-in XPath function call the evaluator checks the
  arguments and the result against the declared signature).
  -Define NAME[,NAME] adds conditional defines (LANDRIXXML_* only), e.g.
  LANDRIXXML_CHECK_SIGNATURES for the suite helpers; not for mac. A local
  build writes the defines it used, one per line, into
  build/<toolchain>/<program>.defines (the suite tools check it).
  Sets: min (fpc322-linux, fpc322-linux-checked, d6, d13-win32),
        dev (before every commit: fpc322-win64, fpc322-win32,
        fpc322-linux-checked, d6, d13-win32, d13-win64),
        all (before a release: everything above plus d6-checked,
        d13-win64-checked, d13-osxarm64, mac and x86 at the end).

  Parallel: with more than one toolchain each builds (and runs its tests)
  in a child process of this script (-Worker), output in
  build/<toolchain>/worker.log, printed when it ends; -Jobs sets how many
  run at once (default: processor count minus 2), -Jobs 1 runs them one
  after the other in this process.

  Build lock: a run holds build/<toolchain>/build.lock (PID, program,
  start time) while it compiles into that folder and runs its tests
  there. A second run that needs the same folder (also another -Program,
  e.g. two suite helpers built at once with -NoRun) waits for it, up to
  15 minutes, and then fails. Different toolchains run at once as
  before. The folders whose runners the x86 step uses (and build/x86 in
  a parallel run) are taken together before anything starts and kept
  until the x86 step is done: while one of them is busy, the run waits
  before it starts any toolchain. The other folders are taken one by one
  when their toolchain starts; a parallel run starts its other
  toolchains while one of them is busy. A worker of a parallel run
  inherits the lock of its folder, so the lock stays while the worker
  runs, also if the run that started it is killed. The file is removed
  when its last holder ends, also when it is killed; a lock left behind
  by a crash is taken over with a warning.

  WSL (*-linux): compiling on /mnt/<drive> is slow (9P file system), so
  a snapshot of source/ and tests/ (tracked and not ignored files,
  without tests/data) goes to ~/landrix-build/<checkout>/<toolchain>/ in
  WSL, is compiled there with -B into a cleared unit folder, and the
  executable is copied back to build/<toolchain>/. The tests run from
  the repository root as before, so they read tests/data and
  tests/data/local.

  x86 machine (SSH alias ai-rtx5090, Windows 11, 32 threads, on all the
  time since 2026-11-23): the test runners of the Windows toolchains
  (fpc*-win32/-win64, d6, d7, d13-win32/-win64, also -checked; not
  fpc331-winarm) are built here and run there, all at once, natively
  instead of in the x86 emulator of this ARM machine. The runners and the
  committed test data (never tests/data/local, so Local.RealWorldFiles
  skips there; also the downloaded Unicode test file, if present) go into a fresh folder under D:\AI-Work, removed
  afterwards; their output: build/<toolchain>/x86.log. -Here runs them
  here; if the machine does not answer (also when it goes away after the
  first check, before any runner was started there) they run here with
  a warning; a connection lost while the runners run counts as their
  failure; with x86 in the list an unreachable machine is
  an error. With -Here and x86 in the list, d7 is only built here and
  runs on x86, and the other runners of the x87 check run here and on
  x86 (a failure on either side counts). -NoRun skips the x86 step.

.EXAMPLE
  ./tools/build.ps1                 # minimum set
  ./tools/build.ps1 all
  ./tools/build.ps1 d6,d7 -NoRun
  ./tools/build.ps1 dev -Here       # the Windows tests on this machine
  ./tools/build.ps1 dev -Jobs 1     # one toolchain after the other
#>
param(
  [string[]]$Toolchains = @('min'),
  [string]$Program = 'tests/LandrixXmlTests.dpr',
  [string[]]$Define = @(),
  [switch]$NoRun,
  [switch]$AllowWarnings,
  [int]$Jobs = 0,
  [switch]$Here,
  # internal: one toolchain in a child process; its tests run on x86
  [switch]$Worker,
  [switch]$X86Deferred,
  # internal: the x86 step in a child process, for these toolchains
  [switch]$X86Worker,
  [string]$X86Names = ''
)

$ErrorActionPreference = 'Stop'
$Define = @($Define | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
foreach ($d in $Define) {
  if ($d -cnotmatch '^LANDRIXXML_[A-Z0-9_]+$') { throw "-Define ${d}: only LANDRIXXML_* names" }
}
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

$Delphi6  = 'D:\Projekte\Borland\Delphi6'
$Delphi7  = 'D:\Projekte\Borland\Delphi7'
$Delphi13 = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
$LocalBin = Join-Path $env:USERPROFILE '.local\bin'
$X86Host = 'ai-rtx5090'
$X86Runners = @('d6', 'd6-checked', 'd7', 'fpc322-win32')
$X86Ssh = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=15', '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=8')
$MacRunner = Join-Path $env:USERPROFILE '.local\share\remote-toolchains\macos-fpc\Run-PascalProgram.ps1'

$Sets = @{
  'min' = @('fpc322-linux', 'fpc322-linux-checked', 'd6', 'd13-win32')
  'dev' = @('fpc322-win64', 'fpc322-win32', 'fpc322-linux-checked', 'd6', 'd13-win32', 'd13-win64')
  'all' = @('fpc322-linux', 'fpc322-linux-checked', 'fpc324-linux', 'fpc331-linux',
            'fpc322-win32', 'fpc322-win64', 'fpc331-winarm',
            'd6', 'd6-checked', 'd7', 'd13-win32', 'd13-win64', 'd13-win64-checked',
            'd13-osxarm64', 'mac', 'x86')
}

$expanded = @()
foreach ($t in ($Toolchains -join ',').Split(',')) {
  # names are case-insensitive: d6 and D6 must not start two runs in one folder
  $t = $t.Trim().ToLowerInvariant()
  if ($t -eq '') { continue }
  if ($Sets.ContainsKey($t)) { $expanded += $Sets[$t] } else { $expanded += $t }
}

$ProgramName = [IO.Path]::GetFileNameWithoutExtension($Program)
$WslRoot = '/mnt/' + $Root.Substring(0, 1).ToLower() + ($Root.Substring(2) -replace '\\', '/')

# The WSL build folder of this checkout: the folder name plus a hash of
# the full path, so the main checkout and its worktrees never share one.
$sha = [Security.Cryptography.SHA256]::Create()
$hash = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Root.ToLowerInvariant()))
$sha.Dispose()
$CheckoutId = ((Split-Path -Leaf $Root) -replace '[^A-Za-z0-9_.-]', '_') + '-' +
  (($hash[0..3] | ForEach-Object { $_.ToString('x2') }) -join '')

# Build locks: toolchain name -> open lock file of this process. The file is
# opened with delete-on-close and without delete sharing: nobody else can
# remove it while this process (or a worker that inherited the handle)
# lives, and Windows removes it when the last of them ends, however it ends.
$LockWaitMinutes = 15
$script:Locks = @{}

# The content of a lock file ("PID 123, LandrixXmlTests, since ..."), or
# $null if it cannot be read (gone, or just being created).
function Get-LockHolder([string]$Path) {
  try {
    $share = [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete
    $fs = New-Object IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, $share)
    try {
      $text = (New-Object IO.StreamReader($fs)).ReadToEnd().Trim()
    } finally {
      $fs.Dispose()
    }
    if ($text -eq '') { return $null }
    return $text
  } catch {
    return $null
  }
}

# Takes the lock of build/<Name> if it is free; $true if this process holds
# it now. A lock file that can be removed has no live holder (a crash or a
# power loss left it): it is taken over with a warning.
function Enter-BuildLockOnce([string]$Name) {
  if ($script:Locks.ContainsKey($Name)) { return $true }
  $dir = Join-Path $Root "build/$Name"
  New-Item -ItemType Directory -Force $dir | Out-Null
  $path = Join-Path $dir 'build.lock'
  for ($attempt = 0; $attempt -lt 2; $attempt++) {
    try {
      $fs = New-Object IO.FileStream($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write,
        [IO.FileShare]::Read, 4096, [IO.FileOptions]::DeleteOnClose)
    } catch {
      $holder = Get-LockHolder $path
      try {
        [IO.File]::Delete($path)
      } catch {
        return $false  # held, or just being released
      }
      if (-not (Test-Path $path) -and $null -ne $holder) {
        $state = 'not running'
        if ($holder -match '^PID (\d+)' -and $null -ne (Get-Process -Id ([int]$Matches[1]) -ErrorAction SilentlyContinue)) {
          $state = 'running, but it does not hold the file'
        }
        Write-Host "  build/${Name}: stale lock taken over ($holder; $state)" -ForegroundColor Yellow
      }
      continue
    }
    $text = 'PID {0}, {1}, since {2}' -f $PID, $ProgramName, (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
    $bytes = [Text.Encoding]::UTF8.GetBytes($text)
    $fs.Write($bytes, 0, $bytes.Length)
    $fs.Flush()
    $script:Locks[$Name] = $fs
    return $true
  }
  return $false
}

# Takes the locks of build/<Name> for all names together, waiting for
# other runs up to $LockWaitMinutes; throws when the time is up. All or
# none: while one folder is busy, the others taken meanwhile are given back,
# so two runs never hold part of each other's set and wait for the rest.
function Enter-BuildLock([string[]]$Names) {
  $Names = @($Names | Sort-Object -Unique)
  $deadline = (Get-Date).AddMinutes($LockWaitMinutes)
  $told = $false
  while ($true) {
    $taken = @()
    $busy = $null
    foreach ($n in $Names) {
      $had = $script:Locks.ContainsKey($n)
      if (-not (Enter-BuildLockOnce $n)) { $busy = $n; break }
      if (-not $had) { $taken += $n }
    }
    if ($null -eq $busy) {
      if ($told) { Write-Host "  build/$($Names -join ', build/') free, going on" -ForegroundColor Yellow }
      return
    }
    foreach ($n in $taken) { Exit-BuildLock $n }
    $holder = Get-LockHolder (Join-Path $Root "build/$busy/build.lock")
    if ((Get-Date) -gt $deadline) {
      throw "build/$busy still in use by another build after $LockWaitMinutes min ($holder)"
    }
    if (-not $told) {
      Write-Host "  build/$busy is in use by another build ($holder), waiting (up to $LockWaitMinutes min)" -ForegroundColor Yellow
      $told = $true
    }
    Start-Sleep -Seconds 2
  }
}

# Makes the lock handles of these names inheritable or not. A worker is
# started with its locks inheritable (and only then), so the lock stays while
# the worker still runs, even if this process is killed or gives up first.
# Only workers are covered, not a compiler this process calls directly.
$script:HandleApi = $null
function Set-LockInheritance([string[]]$Names, [bool]$On) {
  if ($null -eq $script:HandleApi) {
    $script:HandleApi = Add-Type -PassThru -Namespace LandrixXmlBuild -Name HandleApi -MemberDefinition (
      '[DllImport("kernel32.dll", SetLastError = true)] ' +
      'public static extern bool SetHandleInformation(IntPtr hObject, int dwMask, int dwFlags);')
  }
  $flag = $(if ($On) { 1 } else { 0 })  # HANDLE_FLAG_INHERIT
  foreach ($n in $Names) {
    if (-not $script:Locks.ContainsKey($n)) { continue }
    $h = $script:Locks[$n].SafeFileHandle.DangerousGetHandle()
    if (-not $script:HandleApi::SetHandleInformation($h, 1, $flag)) { throw "SetHandleInformation failed for build/$n/build.lock" }
  }
}

function Exit-BuildLock([string]$Name) {
  if (-not $script:Locks.ContainsKey($Name)) { return }
  $script:Locks[$Name].Dispose()  # removes the file (delete-on-close)
  $script:Locks.Remove($Name)
}

function Exit-AllBuildLocks {
  foreach ($n in @($script:Locks.Keys)) { Exit-BuildLock $n }
}

function Count-OwnDiagnostics([string[]]$Lines) {
  # Delphi: file.pas(12) Warning: ...   FPC: file.pas(12,5) Warning: ...
  # Language-independent (the local Delphi 13 prints "Warnung"/"Hinweis"):
  # every compiler line pointing into a source file is a diagnostic. Errors
  # already fail through the exit code.
  $own = $Lines | Where-Object {
    $_ -match '\.(pas|inc|dpr|lpr)\(\d+(,\d+)?\)'
  }
  return @($own)
}

# a toolchain whose test runner can run on the x86 machine
function Test-X86Toolchain([string]$Name) {
  return $Name -match '^(fpc\d+-win(32|64)|d(6|7)|d13-win(32|64))(-checked)?$'
}

function Invoke-Toolchain([string]$Name) {
  $out = "build/$Name"
  New-Item -ItemType Directory -Force $out | Out-Null
  # the output of an earlier x86 run must not stand next to this one
  Remove-Item -Force -ErrorAction SilentlyContinue "$out/x86.log", "$out/x86.log.err"
  $exe = $null
  $log = @()
  $runCmd = $null
  $Base = $Name -replace '-checked$', ''
  $Checked = $Base -ne $Name
  $fpcChecks = if ($Checked) { @('-Co', '-Cr') } else { @() }
  $dccChecks = if ($Checked) { @('-$Q+', '-$R+') } else { @() }
  $defines = @($Define)
  if ($Checked -and $defines -notcontains 'LANDRIXXML_CHECK_SIGNATURES') { $defines += 'LANDRIXXML_CHECK_SIGNATURES' }
  $fpcChecks += @($defines | ForEach-Object { "-d$_" })
  $dccChecks += @($defines | ForEach-Object { "-D$_" })

  switch -Regex ($Base) {
    '^fpc(\d+)-linux$' {
      $fpc = "~/.local/bin/fpc$($Matches[1])"
      $opts = "-B -vewnhi $($fpcChecks -join ' ') -Fusource -Fisource"
      # The snapshot: source/ and tests/ without tests/data, tracked and
      # not ignored files that exist (as the Mac runner takes them)
      $files = @(git -c core.quotepath=off ls-files -co --exclude-standard source tests)
      if ($LASTEXITCODE -ne 0) { throw 'git ls-files failed' }
      $files = @($files | Where-Object { $_ -notlike 'tests/data/*' -and (Test-Path -LiteralPath $_ -PathType Leaf) })
      $prog = ($Program -replace '\\', '/') -replace '^\./', ''
      if ($files -contains $prog) {
        # Compiled in the WSL file system: on /mnt/<drive> every file access
        # goes through 9P, which makes the compiler much slower. Sources and
        # units are cleared first, so nothing of an earlier build is left
        # (as with -B in build/<toolchain>); the executable comes back to
        # build/<toolchain>/.
        $list = "$out/snapshot.txt"
        $tar = "$out/snapshot.tar"
        try {
          [IO.File]::WriteAllLines((Join-Path $Root $list), [string[]]$files)
          & tar.exe --no-recursion -cf $tar -T $list | Out-Host
          if ($LASTEXITCODE -ne 0) { throw 'tar failed' }
          $n = "`$HOME/landrix-build/$CheckoutId/$Name"
          $cmd = "n=$n; rm -rf `$n/src `$n/out && mkdir -p `$n/src `$n/out && tar -xf '$WslRoot/$tar' -C `$n/src && cd `$n/src || exit 90; " +
            "$fpc $opts -FU../out -FE../out $prog 2>&1; c=`$?; " +
            "if [ `$c -eq 0 ]; then rm -f '$WslRoot/$out/$ProgramName' && cp `$n/out/$ProgramName '$WslRoot/$out/$ProgramName' || c=91; fi; exit `$c"
          $log = & wsl.exe -e bash -lc $cmd
          $code = $LASTEXITCODE
          if ($code -eq 90) { $log = @($log) + 'copying the sources into the WSL file system failed' }
          if ($code -eq 91) { $log = @($log) + "copying $ProgramName back to $out failed" }
        } finally {
          Remove-Item -Force -ErrorAction SilentlyContinue $tar, $list
        }
      } else {
        # a program outside source/ and tests/: compiled in place
        $cmd = "cd '$WslRoot' && $fpc $opts -FU$out -FE$out $Program 2>&1"
        $log = & wsl.exe -e bash -lc $cmd
        $code = $LASTEXITCODE
      }
      $runCmd = { & wsl.exe -e bash -lc "cd '$WslRoot' && ./build/$Name/$ProgramName" }
    }
    '^fpc\d+-win(32|64|arm)$' {
      $wrapper = Join-Path $LocalBin "$Base.cmd"
      $log = & $wrapper -B -vewnhi @fpcChecks -Fusource -Fisource "-FU$out" "-FE$out" $Program 2>&1
      $code = $LASTEXITCODE
      $exe = "$out/$ProgramName.exe"
    }
    '^d(6|7)$' {
      $d = if ($Matches[1] -eq '6') { $Delphi6 } else { $Delphi7 }
      # Absolute path: dcc32 of Delphi 6 and 7 ignores a relative -N path
      # such as "-Nbuild\d6" and writes the .dcu files next to the sources.
      $winOut = (Join-Path $Root $out) -replace '/', '\'
      $log = & "$d\Bin\dcc32.exe" -B -Q -W -H @dccChecks "-U$d\Lib;source;tests" '-Isource' "-N$winOut" "-E$winOut" ($Program -replace '/', '\') 2>&1
      $code = $LASTEXITCODE
      $exe = "$out/$ProgramName.exe"
    }
    '^d13-win(32|64)$' {
      $bits = $Matches[1]
      $dcc = if ($bits -eq '32') { 'dcc32.exe' } else { 'dcc64.exe' }
      $log = & "$Delphi13\bin\$dcc" -B -Q -W -H @dccChecks '-NSSystem;System.Win;Winapi' "-U$Delphi13\lib\win$bits\release;source;tests" '-Isource' "-NU$out" "-E$out" $Program 2>&1
      $code = $LASTEXITCODE
      $exe = "$out/$ProgramName.exe"
    }
    '^d13-osxarm64$' {
      # Compile only: linking needs the macOS SDK (imported through PAServer),
      # which is not set up. -Program is ignored here.
      $code = 0
      $log = @()
      $units = @(Get-ChildItem source -Filter *.pas | Sort-Object Name) +
               @(Get-ChildItem tests -Filter *.pas | Sort-Object Name)
      foreach ($unit in $units) {
        $log += "--- $($unit.Name)"
        $log += & "$Delphi13\bin\dccosxarm64.exe" -B -Q -W -H @dccChecks '-NSSystem' "-U$Delphi13\lib\osxarm64\release;source;tests" '-Isource' "-NU$out" $unit.FullName 2>&1
        if ($LASTEXITCODE -ne 0) { $code = $LASTEXITCODE }
      }
      $log = @($log | ForEach-Object { "$_" })
      $log | Set-Content -Encoding utf8 "$out/build.log"
      $diag = Count-OwnDiagnostics $log
      if ($code -ne 0) {
        # later units keep compiling, so show the error lines, not only the tail
        $log | Where-Object { $_ -match 'Fehler|Error|Schwerwiegend|Fatal' } | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
      } else {
        $diag | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
        Write-Host '  compiled only (not linked, tests not run)'
      }
      return @{ Name = $Name; Build = $code; Diag = $diag.Count; Run = $null; Log = $log }
    }
    '^mac$' {
      if (-not (Test-Path $MacRunner)) { throw "Mac runner not found: $MacRunner" }
      if ($Define.Count -gt 0) { throw '-Define is not supported for mac' }
      $log = & $MacRunner -Repository $Root -Program $Program -UnitPath 'source' -NoRun:$NoRun 2>&1
      $code = $LASTEXITCODE
      $log = @($log | ForEach-Object { "$_" })
      $log | Set-Content -Encoding utf8 "$out/build.log"
      Count-OwnDiagnostics $log | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
      $log | Where-Object { $_ -match 'test\(s\)|^FAIL|^ERROR|Fatal|Error:' } | ForEach-Object { Write-Host $_ }
      return @{ Name = $Name; Build = $code; Diag = (Count-OwnDiagnostics $log).Count; Run = $code; Log = $log }
    }
    default { throw "Unknown toolchain: $Name" }
  }

  $log = @($log | ForEach-Object { "$_" })
  $log | Set-Content -Encoding utf8 "$out/build.log"
  [IO.File]::WriteAllLines((Join-Path $Root "$out/$ProgramName.defines"), [string[]]$defines)
  $diag = Count-OwnDiagnostics $log
  $result = @{ Name = $Name; Build = $code; Diag = $diag.Count; Run = $null; Log = $log }
  if ($code -ne 0) {
    $log | Select-Object -Last 30 | ForEach-Object { Write-Host "  $_" }
    return $result
  }
  $diag | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
  if (-not $NoRun -and -not ($X86Deferred -and (Test-X86Toolchain $Name))) {
    if ($runCmd) { & $runCmd | Out-Host } else { & $exe $Root | Out-Host }
    $result.Run = $LASTEXITCODE
  }
  return $result
}

# Runs the test runners of the toolchains in $Names on the x86 machine, all
# at once, in a fresh folder with the committed test data; the folder is
# removed afterwards. Returns name -> exit code (1 for a runner that did not
# report) and whether the step itself failed.
function Invoke-X86Runs([string[]]$Names) {
  $out = 'build/x86'
  New-Item -ItemType Directory -Force $out | Out-Null
  $codes = @{}
  $failed = $false
  $procs = @()
  if ($ProgramName -match '[^A-Za-z0-9_.-]') { throw "x86: the program name '$ProgramName' needs quoting on the remote side" }
  $files = @()
  foreach ($r in $Names) {
    $f = "build/$r/$ProgramName.exe"
    if (-not (Test-Path $f)) { throw "$f missing: build $r first" }
    $files += $f
  }
  $data = @(git -c core.quotepath=off ls-files tests/data)
  if ($LASTEXITCODE -ne 0) { throw 'git ls-files failed' }
  $files += @($data | Where-Object { ($_ -ne 'tests/data/local') -and ($_ -notlike 'tests/data/local/*') })
  # the downloaded Unicode test file (git-ignored, public): without it
  # Normalize.UnicodeSuite is skipped there
  $unicode = 'tests/data/unicode-suite/NormalizationTest.txt'
  if (Test-Path -LiteralPath $unicode -PathType Leaf) { $files += $unicode }
  $id = "$(Get-Date -Format 'yyyyMMdd-HHmmss')-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
  $dir = "landrix-xml-$id"
  $list = "$out/x86-$id.txt"
  $tar = "$out/x86-$id.tar"
  $created = $false
  $sw = [Diagnostics.Stopwatch]::StartNew()
  try {
    $files = @($files | ForEach-Object { $_.TrimEnd([char]13) })
    [IO.File]::WriteAllLines((Join-Path $Root $list), [string[]]$files)
    & tar.exe --no-recursion -cf $tar -T $list | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'tar failed' }
    # every file of the list must be in the tar: a runner without its test
    # data would skip tests or fail for the wrong reason
    $members = @(& tar.exe -tf $tar)
    if (($LASTEXITCODE -ne 0) -or ($members.Count -ne $files.Count)) {
      throw "the tar holds $($members.Count) of $($files.Count) files"
    }
    & ssh.exe -n @X86Ssh $X86Host "mkdir D:\AI-Work\$dir" | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "ssh to $X86Host failed (exit code $LASTEXITCODE)" }
    $created = $true
    & scp.exe -q @X86Ssh $tar "${X86Host}:D:/AI-Work/$dir/x86.tar" | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'scp failed' }
    & ssh.exe -n @X86Ssh $X86Host "cd /d D:\AI-Work\$dir && tar -xf x86.tar && del x86.tar" | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'unpacking failed' }
    # one ssh session per runner, all at once (temporary files go next to
    # each runner, so they do not meet)
    foreach ($r in $Names) {
      $log = Join-Path $Root "build/$r/x86.log"
      Remove-Item -Force -ErrorAction SilentlyContinue $log, "$log.err"
      $remote = "cd /d D:\AI-Work\$dir && build\$r\$ProgramName.exe ."
      $argList = @('-n') + $X86Ssh + @($X86Host, "`"$remote`"")
      $p = Start-Process -FilePath 'ssh.exe' -ArgumentList $argList -NoNewWindow -PassThru `
        -RedirectStandardOutput $log -RedirectStandardError "$log.err"
      $null = $p.Handle  # keeps the exit code readable after the process ends
      $procs += @{ Name = $r; Proc = $p; Log = $log }
    }
    foreach ($job in $procs) {
      $job.Proc.WaitForExit()
      $code = $job.Proc.ExitCode
      if ($null -eq $code) { $code = 1 }
      $codes[$job.Name] = $code
      $lines = @()
      if (Test-Path $job.Log) { $lines = @(Get-Content $job.Log) }
      if ((Test-Path "$($job.Log).err") -and (Get-Item "$($job.Log).err").Length -gt 0) {
        $lines += @(Get-Content "$($job.Log).err" | Where-Object { $_ -notmatch '^\*\*' })
      }
      Write-Host "  $($job.Name) (exit code $code)" -ForegroundColor Cyan
      $lines | Where-Object { $_ -match 'test\(s\)|^FAIL|^ERROR' } | ForEach-Object { Write-Host "    $_" }
      if ($code -ne 0) { $lines | Select-Object -Last 15 | ForEach-Object { Write-Host "    $_" } }
    }
  } catch {
    Write-Host "  $_" -ForegroundColor Red
    $failed = $true
  } finally {
    # runners started before an error keep using the folder: wait for them
    foreach ($job in $procs) {
      if (-not $job.Proc.HasExited) { $job.Proc.WaitForExit() }
    }
    try {
      if ($created) {
        & ssh.exe -n @X86Ssh $X86Host "rmdir /s /q D:\AI-Work\$dir" | Out-Host
        if ($LASTEXITCODE -ne 0) {
          Write-Host "  could not remove D:\AI-Work\$dir on $X86Host" -ForegroundColor Red
          $failed = $true
        }
      }
    } finally {
      Remove-Item -Force -ErrorAction SilentlyContinue $tar, $list
    }
  }
  Write-Host ("  x86: {0:N1} min" -f $sw.Elapsed.TotalMinutes)
  return @{ Codes = $codes; Failed = $failed }
}

# The runners of the x86 step: the Windows toolchains built (deferred), with
# -Here and x86 in the list d7, and with x86 in the list the Win32 runners of
# the x87 check (also built before this call). $Built: results of this call.
function Get-X86Names($Built) {
  $names = @()
  if ($X86Deferred) {
    $names += @($Built | Where-Object { $_.Build -eq 0 -and (Test-X86Toolchain $_.Name) } | ForEach-Object { $_.Name })
  } elseif ($X86HereD7) {
    $names += @($Built | Where-Object { $_.Build -eq 0 -and $_.Name -like 'd7*' } | ForEach-Object { $_.Name })
  }
  if ($X86Listed -and $null -eq $x86Error) {
    foreach ($r in $X86Runners) {
      $b = @($Built | Where-Object { $_.Name -eq $r })
      if ($b.Count -gt 0 -and $b[0].Build -ne 0) { continue }
      if ($names -notcontains $r) { $names += $r }
    }
  }
  return $names
}

# Whether the x86 step may still use the runner in build/<Name>: then the
# lock of that folder stays until the end of this run.
function Test-X86Keep([string]$Name) {
  if ($X86Deferred -and (Test-X86Toolchain $Name)) { return $true }
  if ($X86HereD7 -and $Name -like 'd7*') { return $true }
  return $X86Listed -and $null -eq $x86Error -and $X86Runners -contains $Name
}

# The result file of a child process: written under another name and then
# renamed, so a child that dies while writing leaves no half file.
function Write-Result([string]$Path, $Value) {
  $json = $Value | ConvertTo-Json -Compress
  [IO.File]::WriteAllText("$Path.tmp", $json)
  Move-Item -Force "$Path.tmp" $Path
}

# The result of a child process, $null if it is missing or not readable or
# the process did not end with exit code 0.
function Read-Result([string]$Path, $Proc) {
  if ($Proc.ExitCode -ne 0 -or -not (Test-Path $Path)) { return $null }
  try {
    return (Get-Content -Raw $Path | ConvertFrom-Json)
  } catch {
    return $null
  }
}

function Invoke-ToolchainSafe([string]$Name) {
  try {
    # a worker runs under the lock its parent took (and it inherited)
    if (-not $Worker) { Enter-BuildLock $Name }
    return Invoke-Toolchain $Name
  } catch {
    Write-Host "  $_" -ForegroundColor Red
    return @{ Name = $Name; Build = -1; Diag = 0; Run = $null }
  }
}

if ($X86Worker) {
  # child process of a parallel run: the x86 step, result as JSON
  try {
    $x = Invoke-X86Runs @($X86Names.Split(',') | Where-Object { $_ -ne '' })
  } catch {
    Write-Host "  $_" -ForegroundColor Red
    $x = @{ Codes = @{}; Failed = $true }
  }
  New-Item -ItemType Directory -Force (Join-Path $Root 'build/x86') | Out-Null
  Write-Result (Join-Path $Root 'build/x86/worker-result.json') @{ Codes = $x.Codes; Failed = $x.Failed }
  exit 0
}

if ($Worker) {
  # child process of a parallel run: one toolchain, result as JSON
  $name = $expanded[0]
  $r = Invoke-ToolchainSafe $name
  Write-Result (Join-Path $Root "build/$name/worker-result.json") @{ Name = $r.Name; Build = $r.Build; Diag = $r.Diag; Run = $r.Run }
  exit 0
}

# The locks this process holds end with the run, also when it fails or
# is stopped with Ctrl+C in a shell that goes on (the files would stay
# open there).
try {
  # Where the Windows tests run. With x86 in the list the machine must answer;
  # without it the tests run here when it does not.
  # Nothing runs with -NoRun, so neither does the x86 step.
  $X86Listed = ($expanded -contains 'x86') -and -not $NoRun
  $local = @($expanded | Where-Object { $_ -ne 'x86' } | Select-Object -Unique)
  $X86Deferred = $false
  $X86Note = $null
  $x86Error = $null
  $wantX86 = -not $NoRun -and ($X86Listed -or (-not $Here -and @($local | Where-Object { Test-X86Toolchain $_ }).Count -gt 0))
  if ($wantX86) {
    # ssh writes to stderr when the machine does not answer; with 'Stop' that
    # would end the script before the fallback
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
      & ssh.exe -n -o BatchMode=yes -o ConnectTimeout=8 $X86Host 'exit' 2>$null | Out-Null
      $probe = $LASTEXITCODE
    } catch {
      $probe = 1
    } finally {
      $ErrorActionPreference = $saved
    }
    if ($probe -ne 0) {
      if ($X86Listed) { $x86Error = "x86 machine $X86Host not reachable" }
      $X86Note = "x86 machine $X86Host not reachable: the Windows tests ran here"
      Write-Host "  $X86Note" -ForegroundColor Yellow
    } elseif (-not $Here) {
      $X86Deferred = $true
    }
  }
  # -Here with x86 in the list: d7 only builds here (the emulator gets some
  # x87 results wrong), the x86 step runs it
  $X86HereD7 = $Here -and $X86Listed -and $null -eq $x86Error

  if ($Jobs -le 0) { $Jobs = [Math]::Max(1, [Environment]::ProcessorCount - 2) }
  $results = @()
  $parallel = -not ($Jobs -eq 1 -or $local.Count -le 1)
  # The folders whose runners the x86 step may use stay locked until the end
  # of the run; they are taken together before anything starts (see
  # Enter-BuildLock), in a parallel run with build/x86, the folder of the
  # x86 child process.
  $reserve = @($local | Where-Object { Test-X86Keep $_ })
  if ($X86Listed -and $null -eq $x86Error) { $reserve += $X86Runners }
  if ($parallel -and $reserve.Count -gt 0) { $reserve += 'x86' }
  try {
    Enter-BuildLock $reserve
  } catch {
    Write-Host "  $_" -ForegroundColor Red
    exit 1
  }
  if (-not $parallel) {
    foreach ($t in $local) {
      Write-Host "=== $t ===" -ForegroundColor Cyan
      $saved = $X86Deferred
      if ($X86HereD7 -and $t -like 'd7*') { $X86Deferred = $true }
      $r = Invoke-ToolchainSafe $t
      $results += $r
      $X86Deferred = $saved
      if ($r.Build -ne 0 -or -not (Test-X86Keep $t)) { Exit-BuildLock $t }
    }
  } else {
    $pwsh = (Get-Process -Id $PID).Path
    $byName = @{}
    $pending = [Collections.ArrayList]@($local)
    $running = @()
    # the x86 step starts as soon as the toolchains whose runners it takes
    # are built, while the others still run
    $x86Wanted = @()
    if ($X86Deferred) { $x86Wanted = @($local | Where-Object { Test-X86Toolchain $_ }) }
    elseif ($X86HereD7) { $x86Wanted = @($local | Where-Object { $_ -like 'd7*' }) }
    # the Win32 runners of the x87 check that this call builds
    if ($X86Listed) { $x86Wanted += @($local | Where-Object { $X86Runners -contains $_ -and $x86Wanted -notcontains $_ }) }
    $x86Started = -not ($X86Deferred -or $X86HereD7 -or ($X86Listed -and $null -eq $x86Error))
    $x86Early = $null
    # toolchains whose build folder another run holds: name -> since when
    $waiting = @{}
    Write-Host "running $($local.Count) toolchains, up to $Jobs at once" -ForegroundColor Cyan
    while ($pending.Count -gt 0 -or $running.Count -gt 0) {
      while ($pending.Count -gt 0 -and $running.Count -lt $Jobs) {
        # the first toolchain whose build folder is free (this process holds
        # its lock until the worker ends, or until the end with the x86 step)
        $t = $null
        foreach ($c in @($pending)) {
          if (Enter-BuildLockOnce $c) {
            if ($waiting.ContainsKey($c)) {
              Write-Host "  build/$c is free, starting $c" -ForegroundColor Yellow
              $waiting.Remove($c)
            }
            $t = $c
            break
          }
          if (-not $waiting.ContainsKey($c)) {
            $waiting[$c] = Get-Date
            $holder = Get-LockHolder (Join-Path $Root "build/$c/build.lock")
            Write-Host "  build/$c is in use by another build ($holder), waiting (up to $LockWaitMinutes min)" -ForegroundColor Yellow
          } elseif (((Get-Date) - $waiting[$c]).TotalMinutes -gt $LockWaitMinutes) {
            $holder = Get-LockHolder (Join-Path $Root "build/$c/build.lock")
            Write-Host "=== $c ===" -ForegroundColor Cyan
            Write-Host "  build/$c still in use by another build after $LockWaitMinutes min ($holder)" -ForegroundColor Red
            $byName[$c] = @{ Name = $c; Build = -1; Diag = 0; Run = $null }
            $waiting.Remove($c)
            $pending.Remove($c)
          }
        }
        if ($null -eq $t) { break }
        $pending.Remove($t)
        $dir = Join-Path $Root "build/$t"
        New-Item -ItemType Directory -Force $dir | Out-Null
        Remove-Item -Force -ErrorAction SilentlyContinue "$dir/worker-result.json", "$dir/worker-result.json.tmp", "$dir/worker.log", "$dir/worker.err"
        $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Toolchains', $t,
          '-Program', "`"$Program`"", '-Worker')
        if ($Define.Count -gt 0) { $argList += @('-Define', ($Define -join ',')) }
        if ($NoRun) { $argList += '-NoRun' }
        if ($AllowWarnings) { $argList += '-AllowWarnings' }
        if ($X86Deferred -or ($X86HereD7 -and $t -like 'd7*')) { $argList += '-X86Deferred' }
        Set-LockInheritance @($t) $true
        try {
          $proc = Start-Process -FilePath $pwsh -ArgumentList $argList -NoNewWindow -PassThru `
            -RedirectStandardOutput "$dir/worker.log" -RedirectStandardError "$dir/worker.err"
        } finally {
          Set-LockInheritance @($t) $false
        }
        $null = $proc.Handle  # keeps the exit code readable after the process ends
        $running += @{ Name = $t; Proc = $proc; Start = Get-Date }
      }
      if (-not $x86Started -and @($x86Wanted | Where-Object { -not $byName.ContainsKey($_) }).Count -eq 0) {
        $x86Started = $true
        $names = @(Get-X86Names @($local | Where-Object { $byName.ContainsKey($_) } | ForEach-Object { $byName[$_] }))
        if ($names.Count -gt 0) {
          $dir = Join-Path $Root 'build/x86'
          New-Item -ItemType Directory -Force $dir | Out-Null
          Remove-Item -Force -ErrorAction SilentlyContinue "$dir/worker-result.json", "$dir/worker-result.json.tmp", "$dir/worker.log", "$dir/worker.err"
          $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Toolchains', 'x86',
            '-Program', "`"$Program`"", '-X86Worker', '-X86Names', ($names -join ','))
          Set-LockInheritance (@($names) + 'x86') $true
          try {
            $proc = Start-Process -FilePath $pwsh -ArgumentList $argList -NoNewWindow -PassThru `
              -RedirectStandardOutput "$dir/worker.log" -RedirectStandardError "$dir/worker.err"
          } finally {
            Set-LockInheritance (@($names) + 'x86') $false
          }
          $null = $proc.Handle
          $running += @{ Name = 'x86'; Proc = $proc; Start = Get-Date; X86 = $true; Names = $names }
        }
      }
      $done = @($running | Where-Object { $_.Proc.HasExited })
      if ($done.Count -eq 0) { Start-Sleep -Milliseconds 500; continue }
      $running = @($running | Where-Object { $done -notcontains $_ })
      foreach ($job in $done) {
        $t = $job.Name
        $dir = "build/$t"
        if ($job.X86) {
          Write-Host ("=== x86: {0} ({1:N1} min) ===" -f ($job.Names -join ', '), ((Get-Date) - $job.Start).TotalMinutes) -ForegroundColor Cyan
          if (Test-Path "$dir/worker.log") { Get-Content "$dir/worker.log" | ForEach-Object { Write-Host $_ } }
          if ((Test-Path "$dir/worker.err") -and (Get-Item "$dir/worker.err").Length -gt 0) {
            Get-Content "$dir/worker.err" | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
          }
          $x86Early = @{ Names = $job.Names; Codes = @{}; Failed = $true }
          $j = Read-Result "$dir/worker-result.json" $job.Proc
          if ($null -ne $j) {
            $x86Early.Failed = [bool]$j.Failed
            foreach ($prop in $j.Codes.PSObject.Properties) { $x86Early.Codes[$prop.Name] = [int]$prop.Value }
          } else {
            Write-Host "  x86 worker ended without a result (exit code $($job.Proc.ExitCode))" -ForegroundColor Red
          }
          Exit-BuildLock 'x86'
          # the runner folders are done with, unless the runners are to run
          # here after all (no runner ran on x86, see below)
          if (-not $X86Deferred -or $x86Early.Codes.Count -gt 0) {
            foreach ($n in $job.Names) { Exit-BuildLock $n }
          }
          continue
        }
        Write-Host ("=== {0} ({1:N1} min) ===" -f $t, ((Get-Date) - $job.Start).TotalMinutes) -ForegroundColor Cyan
        if (Test-Path "$dir/worker.log") { Get-Content "$dir/worker.log" | ForEach-Object { Write-Host $_ } }
        if ((Test-Path "$dir/worker.err") -and (Get-Item "$dir/worker.err").Length -gt 0) {
          Get-Content "$dir/worker.err" | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
        }
        $j = Read-Result "$dir/worker-result.json" $job.Proc
        if ($null -ne $j) {
          $byName[$t] = @{ Name = $t; Build = [int]$j.Build; Diag = [int]$j.Diag; Run = $(if ($null -eq $j.Run) { $null } else { [int]$j.Run }) }
        } else {
          Write-Host "  worker ended without a result (exit code $($job.Proc.ExitCode))" -ForegroundColor Red
          $byName[$t] = @{ Name = $t; Build = -1; Diag = 0; Run = $null }
        }
        if ($byName[$t].Build -ne 0 -or -not (Test-X86Keep $t)) { Exit-BuildLock $t }
      }
    }
    # the order of the list
    foreach ($t in $local) { $results += $byName[$t] }
  }

  $x86Run = @()
  if ($null -ne $x86Early) {
    $x86Run = $x86Early.Names
    $x86 = $x86Early
  } else {
    $x86Run = @(Get-X86Names $results)
  }
  if ($x86Run.Count -gt 0) {
    if ($null -eq $x86Early) {
      Write-Host "=== x86: $($x86Run -join ', ') ===" -ForegroundColor Cyan
      try {
        $x86 = Invoke-X86Runs $x86Run
      } catch {
        Write-Host "  $_" -ForegroundColor Red
        $x86 = @{ Codes = @{}; Failed = $true }
      }
    }
    # the machine went away after the probe: the deferred runners run here
    if ($X86Deferred -and $x86.Codes.Count -eq 0) {
      $X86Note = "x86 step failed before any runner ran: the Windows tests ran here"
      Write-Host "  $X86Note" -ForegroundColor Yellow
      foreach ($r in $results) {
        if ($x86Run -notcontains $r.Name) { continue }
        Write-Host "=== $($r.Name) (here) ===" -ForegroundColor Cyan
        & "build/$($r.Name)/$ProgramName.exe" $Root | Out-Host
        $x86.Codes[$r.Name] = $LASTEXITCODE
        $r.Where = 'here'
      }
      # with x86 in the list the machine must run them: still a failure
      if (-not $X86Listed) { $x86.Failed = $false }
    }
    foreach ($r in $results) {
      if ($x86Run -notcontains $r.Name) { continue }
      $c = $x86.Codes[$r.Name]
      if ($null -eq $c) { $c = 1 }
      if ($null -ne $r.Run) {
        # ran here as well (-Here with x86 in the list): a failure here stays
        if ($r.Run -eq 0) { $r.Run = $c }
        $r.Where = 'here and x86'
      } elseif ($r.Where -ne 'here') {
        $r.Run = $c
        $r.Where = 'x86'
      } else {
        $r.Run = $c
      }
    }
    if ($X86Listed) {
      $extra = @($x86Run | Where-Object { @($results | ForEach-Object { $_.Name }) -notcontains $_ })
      $code = $(if ($x86.Failed) { 1 } else { 0 })
      foreach ($n in $extra) { if ($x86.Codes[$n] -ne 0) { $code = 1 } }
      $results += @{ Name = 'x86'; Build = 0; Diag = 0; Run = $code; Where = 'x86' }
    } elseif ($x86.Failed) {
      $results += @{ Name = 'x86'; Build = 0; Diag = 0; Run = 1; Where = 'x86' }
    }
  } elseif ($X86Listed) {
    if ($x86Error) {
      $results += @{ Name = 'x86'; Build = 0; Diag = 0; Run = 1; State = 'NOT REACHABLE' }
      Write-Host "  x86: $x86Error" -ForegroundColor Red
    }
  }
} finally {
  Exit-AllBuildLocks
}

Write-Host ''
Write-Host 'Summary' -ForegroundColor Cyan
if ($X86Note) { Write-Host $X86Note -ForegroundColor Yellow }
$failed = $false
foreach ($r in $results) {
  $state = 'OK'
  if ($r.Build -ne 0) { $state = 'BUILD FAILED'; $failed = $true }
  elseif ($r.Diag -gt 0 -and -not $AllowWarnings) { $state = "WARNINGS ($($r.Diag))"; $failed = $true }
  if ($r.Build -eq 0 -and $null -ne $r.Run -and $r.Run -ne 0) { $state = "TESTS FAILED"; $failed = $true }
  if ($r.State) { $state = $r.State }
  if ($r.Name -ne 'x86' -and $r.Where -match 'x86') { $state += " (tests $($r.Where -replace '^x86$', 'on x86'))" }
  '{0,-20} {1}' -f $r.Name, $state | Write-Host
}
if ($failed) { exit 1 } else { exit 0 }
