<#
.SYNOPSIS
  Builds and runs the LandrixXml test runner with one or more local toolchains.

.DESCRIPTION
  Every toolchain writes to build/<toolchain>/ so compiled units never mix.
  Compiler warnings, hints and notes that point into this repository count as
  failures (target: zero on all compilers).

  Toolchain names:
    fpc322-linux fpc324-linux fpc331-linux   FPC under WSL (x86_64-linux)
    fpc322-win32 fpc322-win64                FPC on Windows
    d6 d7                                    Delphi 6 / Delphi 7 (Win32)
    d13-win32 d13-win64                      Delphi 13
    d13-osxarm64                             Delphi 13 macOS ARM64 (LLVM back end),
                                             compile only: every unit under source/
                                             and tests/ is compiled, nothing is
                                             linked or run (no macOS SDK imported)
    mac                                      FPC 3.2.4 on the Mac via SSH
    fpc331-winarm                            FPC on Windows ARM64 via SSH
    fpc322-linuxarm fpc324-linuxarm
    fpc331-linuxarm                          FPC under WSL on the same ARM64
                                             machine (aarch64-linux) via SSH
  Append "-checked" to any toolchain but mac (e.g. fpc322-linux-checked,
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
        all (before a release: everything above plus fpc324-linux,
        fpc331-linux, d6-checked, d7, d7-checked, d13-win64-checked,
        d13-osxarm64, mac and the ARM64 toolchains, also fpc322-linuxarm-checked).

  Parallel: with more than one toolchain each builds (and runs its tests)
  in a child process of this script (-Worker), output in
  build/<toolchain>/worker.log, printed when it ends; -Jobs sets how many
  run at once (default: processor count minus 2), -Jobs 1 runs them one
  after the other in this process.

  Build lock: a run holds build/<toolchain>/build.lock (PID, program,
  start time) while it compiles into that folder and runs its tests
  there. A second run that needs the same folder (also another -Program,
  e.g. two suite helpers built at once with -NoRun) waits for it, up to
  15 minutes, and then fails. The folders are taken one by one when
  their toolchain starts: different toolchains run at once, and a
  parallel run starts its other toolchains while one folder is busy. A
  worker of a parallel run inherits the lock of its folder, so the lock
  stays while the worker runs, also if the run that started it is
  killed. The file is removed when its last holder ends, also when it is
  killed; a lock left behind by a crash is taken over with a warning.

  WSL (*-linux): compiling on /mnt/<drive> is slow (9P file system), so
  a snapshot of source/ and tests/ (tracked and not ignored files,
  without tests/data) goes to ~/landrix-build/<checkout>/<toolchain>/ in
  WSL, is compiled there with -B into a cleared unit folder, and the
  executable is copied back to build/<toolchain>/. The tests run from
  the repository root as before, so they read tests/data and
  tests/data/local.

  ARM64 machine (SSH alias arm-tests, Windows 11 on ARM with WSL): the
  toolchains *-winarm and *-linuxarm are built and run there, each in a
  fresh folder under D:\AI-Work that is removed afterwards. It gets the
  tracked and not ignored files of source/ and tests/ (never
  tests/data/local, so Local.RealWorldFiles skips there) and the
  downloaded Unicode test file, if present. The build log comes back
  into build/<toolchain>/build.log; the executable goes with the folder.

  The ARM64 machine and the Mac are not always on. One that does not
  answer at the start is no failure of the code: its toolchains are
  listed as NOT RUN, and the exit code is 3 if nothing else failed. A
  connection lost later counts as a failure.

  Exit codes: 0 everything green, 1 a failure, 3 no failure, but
  toolchains that did not run.

.EXAMPLE
  ./tools/build.ps1                 # minimum set
  ./tools/build.ps1 all
  ./tools/build.ps1 d6,d7 -NoRun
  ./tools/build.ps1 fpc331-winarm,fpc322-linuxarm
  ./tools/build.ps1 dev -Jobs 1     # one toolchain after the other
#>
param(
  [string[]]$Toolchains = @('min'),
  [string]$Program = 'tests/LandrixXmlTests.dpr',
  [string[]]$Define = @(),
  [switch]$NoRun,
  [switch]$AllowWarnings,
  [int]$Jobs = 0,
  # internal: one toolchain in a child process
  [switch]$Worker
)

$ErrorActionPreference = 'Stop'
$Define = @($Define | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
foreach ($d in $Define) {
  if ($d -cnotmatch '^LANDRIXXML_[A-Z0-9_]+$') { throw "-Define ${d}: only LANDRIXXML_* names" }
}
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
# messages of wsl.exe itself in UTF-8 instead of UTF-16
$env:WSL_UTF8 = '1'

$Delphi6  = 'D:\Projekte\Borland\Delphi6'
$Delphi7  = 'D:\Projekte\Borland\Delphi7'
$Delphi13 = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
$LocalBin = Join-Path $env:USERPROFILE '.local\bin'
# the tar of Windows: from Git Bash another tar.exe comes first in the PATH
$Tar = Join-Path $env:SystemRoot 'System32\tar.exe'
$ArmHost = 'arm-tests'
$MacHost = 'macos-tests'
$SshOptions = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=15', '-o', 'ServerAliveInterval=15', '-o', 'ServerAliveCountMax=8')
# downloaded, git-ignored test data the runner reads: without the file
# Normalize.UnicodeSuite (1.5 million checks) is skipped
$UnicodeFile = 'tests/data/unicode-suite/NormalizationTest.txt'
$MacRunner = Join-Path $env:USERPROFILE '.local\share\remote-toolchains\macos-fpc\Run-PascalProgram.ps1'

$Sets = @{
  'min' = @('fpc322-linux', 'fpc322-linux-checked', 'd6', 'd13-win32')
  'dev' = @('fpc322-win64', 'fpc322-win32', 'fpc322-linux-checked', 'd6', 'd13-win32', 'd13-win64')
  'all' = @('fpc322-linux', 'fpc322-linux-checked', 'fpc324-linux', 'fpc331-linux',
            'fpc322-win32', 'fpc322-win64',
            'd6', 'd6-checked', 'd7', 'd7-checked', 'd13-win32', 'd13-win64', 'd13-win64-checked',
            'd13-osxarm64', 'mac',
            'fpc331-winarm', 'fpc322-linuxarm', 'fpc322-linuxarm-checked', 'fpc324-linuxarm', 'fpc331-linuxarm')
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

# the machine a toolchain runs on, $null for this one
function Get-RemoteHost([string]$Name) {
  if ($Name -eq 'mac') { return $MacHost }
  if ($Name -match '^fpc\d+-(win|linux)arm(-checked)?$') { return $ArmHost }
  return $null
}

# ssh writes to stderr when the machine does not answer; with 'Stop' that
# would end the script
function Test-RemoteHost([string]$HostName) {
  $saved = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & ssh.exe -n -o BatchMode=yes -o ConnectTimeout=8 $HostName 'exit' 2>$null | Out-Null
    return $LASTEXITCODE -eq 0
  } catch {
    return $false
  } finally {
    $ErrorActionPreference = $saved
  }
}

# A command on the ARM64 machine: its output lines and exit code. Without
# ssh's own "**" notes on stderr.
function Invoke-Arm([string]$Command) {
  $saved = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    $lines = @(& ssh.exe -n @SshOptions $ArmHost $Command 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -notmatch '^\*\* ' })
    return @{ Lines = $lines; Code = $LASTEXITCODE }
  } finally {
    $ErrorActionPreference = $saved
  }
}

# Builds and runs one toolchain on the ARM64 machine, in a fresh folder
# under D:\AI-Work that is removed afterwards. $Kind: win or linux.
function Invoke-ArmToolchain([string]$Name, [string]$Fpc, [string]$Kind, [string[]]$Options) {
  $out = "build/$Name"
  $prog = ($Program -replace '\\', '/') -replace '^\./', ''
  if ($prog -notmatch '^(source|tests)/[A-Za-z0-9_./-]+$') { throw "${Name}: only programs under tests/ or source/" }
  $files = @(git -c core.quotepath=off ls-files -co --exclude-standard source tests)
  if ($LASTEXITCODE -ne 0) { throw 'git ls-files failed' }
  $files = @($files | Where-Object { ($_ -notlike 'tests/data/local/*') -and (Test-Path -LiteralPath $_ -PathType Leaf) })
  if (Test-Path -LiteralPath $UnicodeFile -PathType Leaf) { $files += $UnicodeFile }
  $id = "$(Get-Date -Format 'yyyyMMdd-HHmmss')-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
  $dir = "D:\AI-Work\landrix-xml-$id"
  $list = "$out/snapshot.txt"
  $tarFile = "$out/snapshot.tar"
  $created = $false
  $result = @{ Name = $Name; Build = -1; Diag = 0; Run = $null; Log = @() }
  try {
    [IO.File]::WriteAllLines((Join-Path $Root $list), [string[]]$files)
    & $Tar --no-recursion -cf $tarFile -T $list | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'tar failed' }
    $r = Invoke-Arm "mkdir $dir\$($out -replace '/', '\')"
    if ($r.Code -ne 0) { throw "creating $dir on $ArmHost failed (exit code $($r.Code)): $($r.Lines -join ' ')" }
    $created = $true
    & scp.exe -q @SshOptions $tarFile "${ArmHost}:$($dir -replace '\\', '/')/snapshot.tar" | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'scp failed' }
    $r = Invoke-Arm "cd /d $dir && tar -xf snapshot.tar && del snapshot.tar"
    if ($r.Code -ne 0) { throw "unpacking failed: $($r.Lines -join ' ')" }
    $line = "-B -vewnhi $($Options -join ' ') -Fusource -Fisource -FU$out -FE$out $prog"
    if ($Kind -eq 'win') {
      $build = "%USERPROFILE%\.local\bin\$Fpc.cmd $line 2>&1"
      $run = "$($out -replace '/', '\')\$ProgramName.exe ."
    } else {
      # bash -l for the user's PATH; inside D:\AI-Work also for WSL
      $build = "wsl.exe -e bash -lc `"~/.local/bin/$($Fpc) $line 2>&1`""
      $run = "wsl.exe -e bash -lc `"./$out/$ProgramName .`""
    }
    $r = Invoke-Arm "cd /d $dir && $build"
    $result.Log = $r.Lines
    $result.Build = $r.Code
    $r.Lines | Set-Content -Encoding utf8 "$out/build.log"
    $diag = Count-OwnDiagnostics $r.Lines
    $result.Diag = $diag.Count
    if ($r.Code -ne 0) {
      $r.Lines | Select-Object -Last 30 | ForEach-Object { Write-Host "  $_" }
      return $result
    }
    $diag | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
    if (-not $NoRun) {
      $r = Invoke-Arm "cd /d $dir && $run"
      $r.Lines | ForEach-Object { Write-Host $_ }
      $result.Run = $r.Code
    }
    return $result
  } finally {
    Remove-Item -Force -ErrorAction SilentlyContinue $tarFile, $list
    if ($created) {
      $r = Invoke-Arm "rmdir /s /q $dir & if exist $dir exit 1"
      if ($r.Code -ne 0) {
        Write-Host "  could not remove $dir on ${ArmHost}: remove it by hand" -ForegroundColor Red
        $result.Build = -1
      }
    }
  }
}

function Invoke-Toolchain([string]$Name) {
  $out = "build/$Name"
  New-Item -ItemType Directory -Force $out | Out-Null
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
        $tarFile = "$out/snapshot.tar"
        try {
          [IO.File]::WriteAllLines((Join-Path $Root $list), [string[]]$files)
          & $Tar --no-recursion -cf $tarFile -T $list | Out-Host
          if ($LASTEXITCODE -ne 0) { throw 'tar failed' }
          $n = "`$HOME/landrix-build/$CheckoutId/$Name"
          $cmd = "n=$n; rm -rf `$n/src `$n/out && mkdir -p `$n/src `$n/out && tar -xf '$WslRoot/$tarFile' -C `$n/src && cd `$n/src || exit 90; " +
            "$fpc $opts -FU../out -FE../out $prog 2>&1; c=`$?; " +
            "if [ `$c -eq 0 ]; then rm -f '$WslRoot/$out/$ProgramName' && cp `$n/out/$ProgramName '$WslRoot/$out/$ProgramName' || c=91; fi; exit `$c"
          $log = & wsl.exe -e bash -lc $cmd
          $code = $LASTEXITCODE
          if ($code -eq 90) { $log = @($log) + 'copying the sources into the WSL file system failed' }
          if ($code -eq 91) { $log = @($log) + "copying $ProgramName back to $out failed" }
        } finally {
          Remove-Item -Force -ErrorAction SilentlyContinue $tarFile, $list
        }
      } else {
        # a program outside source/ and tests/: compiled in place
        $cmd = "cd '$WslRoot' && $fpc $opts -FU$out -FE$out $Program 2>&1"
        $log = & wsl.exe -e bash -lc $cmd
        $code = $LASTEXITCODE
      }
      $runCmd = { & wsl.exe -e bash -lc "cd '$WslRoot' && ./build/$Name/$ProgramName" }
    }
    '^(fpc\d+)-(win|linux)arm$' {
      # the wrappers there: fpc331-winarm.cmd in Windows, fpc331 in WSL
      $kind = $Matches[2]
      $fpc = if ($kind -eq 'win') { $Base } else { $Matches[1] }
      return Invoke-ArmToolchain $Name $fpc $kind $fpcChecks
    }
    '^fpc\d+-win(32|64)$' {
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
      $extra = @(if (Test-Path -LiteralPath $UnicodeFile -PathType Leaf) { $UnicodeFile })
      $log = & $MacRunner -Repository $Root -Program $Program -UnitPath 'source' -ExtraFile $extra -HostAlias $MacHost -NoRun:$NoRun 2>&1
      $code = $LASTEXITCODE
      $log = @($log | ForEach-Object { "$_" })
      $log | Set-Content -Encoding utf8 "$out/build.log"
      Count-OwnDiagnostics $log | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
      $log | Where-Object { $_ -match 'test\(s\)|skipped:|^FAIL|^ERROR|Fatal|Error:' } | ForEach-Object { Write-Host $_ }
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
  if (-not $NoRun) {
    if ($runCmd) { & $runCmd | Out-Host } else { & $exe $Root | Out-Host }
    $result.Run = $LASTEXITCODE
  }
  return $result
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
  $local = @($expanded | Select-Object -Unique)
  # toolchains on a machine that does not answer do not run
  $notRun = @{}
  foreach ($h in @($local | ForEach-Object { Get-RemoteHost $_ } | Where-Object { $_ } | Select-Object -Unique)) {
    if (Test-RemoteHost $h) { continue }
    Write-Host "  $h does not answer: its toolchains do not run" -ForegroundColor Yellow
    foreach ($t in $local) {
      if ((Get-RemoteHost $t) -eq $h) { $notRun[$t] = @{ Name = $t; Build = 0; Diag = 0; Run = $null; State = "NOT RUN ($h does not answer)" } }
    }
  }
  $wanted = $local
  $local = @($wanted | Where-Object { -not $notRun.ContainsKey($_) })

  if ($Jobs -le 0) { $Jobs = [Math]::Max(1, [Environment]::ProcessorCount - 2) }
  $results = @()
  $parallel = -not ($Jobs -eq 1 -or $local.Count -le 1)
  if (-not $parallel) {
    foreach ($t in $local) {
      Write-Host "=== $t ===" -ForegroundColor Cyan
      $results += Invoke-ToolchainSafe $t
      Exit-BuildLock $t
    }
  } else {
    $pwsh = (Get-Process -Id $PID).Path
    $byName = @{}
    $pending = [Collections.ArrayList]@($local)
    $running = @()
    # toolchains whose build folder another run holds: name -> since when
    $waiting = @{}
    Write-Host "running $($local.Count) toolchains, up to $Jobs at once" -ForegroundColor Cyan
    while ($pending.Count -gt 0 -or $running.Count -gt 0) {
      while ($pending.Count -gt 0 -and $running.Count -lt $Jobs) {
        # the first toolchain whose build folder is free (this process holds
        # its lock until the worker ends)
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
      $done = @($running | Where-Object { $_.Proc.HasExited })
      if ($done.Count -eq 0) { Start-Sleep -Milliseconds 500; continue }
      $running = @($running | Where-Object { $done -notcontains $_ })
      foreach ($job in $done) {
        $t = $job.Name
        $dir = "build/$t"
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
        Exit-BuildLock $t
      }
    }
    # the order of the list
    foreach ($t in $local) { $results += $byName[$t] }
  }

  # the order of the list, with those that did not run
  $results = @(foreach ($t in $wanted) {
    if ($notRun.ContainsKey($t)) { $notRun[$t] } else { $results | Where-Object { $_.Name -eq $t } | Select-Object -First 1 }
  })
} finally {
  Exit-AllBuildLocks
}

Write-Host ''
Write-Host 'Summary' -ForegroundColor Cyan
$failed = $false
foreach ($r in $results) {
  $state = 'OK'
  if ($r.Build -ne 0) { $state = 'BUILD FAILED'; $failed = $true }
  elseif ($r.Diag -gt 0 -and -not $AllowWarnings) { $state = "WARNINGS ($($r.Diag))"; $failed = $true }
  if ($r.Build -eq 0 -and $null -ne $r.Run -and $r.Run -ne 0) { $state = "TESTS FAILED"; $failed = $true }
  if ($r.State) { $state = $r.State }
  '{0,-24} {1}' -f $r.Name, $state | Write-Host
}
if ($failed) { exit 1 } elseif ($notRun.Count -gt 0) { exit 3 } else { exit 0 }
