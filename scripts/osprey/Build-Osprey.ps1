<#
.SYNOPSIS
  Builds Osprey, a GPL-2.0-only fork of KytyPS5, on Windows.

.DESCRIPTION
  1. Installs Git, Python 3.12 and Visual Studio 2022 Build Tools (C++ workload, Clang, CMake and Ninja) with
     winget, if missing.
  2. Downloads glslang 16.7.0, aqtinstall 3.3.0 and Qt 6.10.3 (msvc2022_64). Every download with a published
     SHA-256 is checked against it.
  3. Only with -OtherEmulators, or when run on its own: installs the official AnyPS5 v0.1.5 Windows release
     and fetches the RPCSX source for reference.
  4. Gets the source. Inside a clone of the Osprey repository (this script in scripts\osprey\), it builds
     that clone and fetches its submodules. Run on its own, it clones KytyPS5 at tag
     KytyPS5-2026-12-04-d3e3251 and applies 0001-Osprey-day-one-fork-of-KytyPS5.patch from its folder.
  5. Configures, builds and installs Osprey with clang-cl and Ninja, then adds an "Osprey" desktop shortcut.

  Inside a clone, Osprey is installed in out\bin, with progress in out\build-status.txt and command
  output in out\logs. Run on its own, the same files go to "PS5 Emulators\Osprey" in your user folder.

.NOTES
  Double-click Build-Osprey.cmd, or run it from PowerShell:
    powershell -NoProfile -ExecutionPolicy Bypass -File scripts\osprey\Build-Osprey.ps1
  It asks for administrator rights only while Git, Python or Visual Studio Build Tools still need installing.
  Safe to run again: finished steps are skipped.
#>
param(
    [string]$Root = (Join-Path $env:USERPROFILE 'PS5 Emulators'),
    [string]$Work = 'C:\osp',
    # Also build virtual_memory_allocation_tests and run its CPU instruction cases.
    [switch]$Tests,
    # Also install the official AnyPS5 release and the RPCSX source next to Osprey.
    [switch]$OtherEmulators,
    # Leave the desktop alone: no "Osprey" shortcut.
    [switch]$NoShortcut
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'   # Invoke-WebRequest is many times faster without its progress bar
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Pick up programs installed since this window's parent started (Git, Python, ...).
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')

# --- Ask for administrator rights, only while something still has to be installed ---------------
# Git, Python and Visual Studio Build Tools install machine-wide; everything after that runs as you.
function Test-ToolsMissing {
    $hasGit    = [bool](Get-Command git -ErrorAction SilentlyContinue)
    $hasPython = [bool](Get-Command python -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*\WindowsApps\*' })
    if (-not $hasPython) { $hasPython = Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'Python312\python.exe') }
    $vswhere   = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $hasVs     = $false
    if (Test-Path -LiteralPath $vswhere) {
        $hasVs = [bool](& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
                            Microsoft.VisualStudio.Component.VC.Llvm.Clang -property installationPath)
    }
    return -not ($hasGit -and $hasPython -and $hasVs)
}
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if ((Test-ToolsMissing) -and -not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'Build tools are missing: continuing in an administrator window.' -ForegroundColor Yellow
    # Pass on exactly the parameters this run was given.
    $argList = "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`""
    foreach ($name in $PSBoundParameters.Keys) {
        $value = $PSBoundParameters[$name]
        if ($value -is [System.Management.Automation.SwitchParameter]) {
            if ($value.IsPresent) { $argList += " -$name" }
        } else {
            $argList += " -$name `"$value`""
        }
    }
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList
    return
}

# --- Keep a click in this window from freezing the build ------------------------------------------
# With QuickEdit on, clicking inside a console window selects text and pauses every program writing to
# it until a key is pressed. Turn QuickEdit off for this window.
Add-Type -Namespace Osprey -Name ConsoleMode -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int nStdHandle);
[DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
[DllImport("kernel32.dll")] public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
'@
$consoleIn   = [Osprey.ConsoleMode]::GetStdHandle(-10)
$consoleMode = [uint32]0
if ([Osprey.ConsoleMode]::GetConsoleMode($consoleIn, [ref]$consoleMode)) {
    # Clear ENABLE_QUICK_EDIT_MODE (0x40), set ENABLE_EXTENDED_FLAGS (0x80).
    [void][Osprey.ConsoleMode]::SetConsoleMode($consoleIn, [uint32](($consoleMode -band (-bnot 0x40)) -bor 0x80))
}

# --- Layout -----------------------------------------------------------------------------------------
# The build tree and toolchain live under a short path without spaces ($Work): deep CMake/Ninja paths
# under a user folder can pass Windows' 260-character limit.
# Inside a clone of Osprey this script is scripts\osprey\Build-Osprey.ps1, and the clone is the source.
$RepoRoot   = $null
$scriptsDir = Split-Path -Parent $PSScriptRoot
if ($scriptsDir) { $RepoRoot = Split-Path -Parent $scriptsDir }
$InRepo = ([bool]$RepoRoot -and (Test-Path -LiteralPath (Join-Path $RepoRoot '.git')) -and
           (Test-Path -LiteralPath (Join-Path $RepoRoot 'OSPREY.md')))
$installOthers = $OtherEmulators -or -not $InRepo

if ($InRepo -and -not $PSBoundParameters.ContainsKey('Root')) {
    $Osprey = Join-Path $RepoRoot 'out'
} else {
    $Osprey = Join-Path $Root 'Osprey'
}
$Downloads = Join-Path $Root '_downloads'
$Logs      = Join-Path $Osprey 'logs'
$Status    = Join-Path $Osprey 'build-status.txt'
$Patch     = Join-Path $Osprey '0001-Osprey-day-one-fork-of-KytyPS5.patch'
$Install   = Join-Path $Osprey 'bin'
$Toolchain = Join-Path $Work 'toolchain'
if ($InRepo) {
    $Src   = $RepoRoot
    $Build = Join-Path $Work 'build-checkout'
} else {
    $Src   = Join-Path $Work 'src'
    $Build = Join-Path $Work 'build'
}

$UpstreamRepo = 'https://github.com/KytyPS5/KytyPS5.git'
$UpstreamTag  = 'KytyPS5-2026-12-04-d3e3251'
$QtVersion    = '6.10.3'

New-Item -ItemType Directory -Force -Path $Osprey, $Logs, $Work, $Toolchain | Out-Null
if ($installOthers) { New-Item -ItemType Directory -Force -Path $Downloads | Out-Null }

# Keep Windows from going to sleep while this script runs (the screen may still turn off).
# Closing the laptop lid can still put it to sleep, depending on the power settings.
Add-Type -Namespace Osprey -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);'
[void][Osprey.Power]::SetThreadExecutionState([uint32]2147483649)   # ES_CONTINUOUS | ES_SYSTEM_REQUIRED

# Let git work on folders created by this elevated session, for this process tree only.
$env:GIT_CONFIG_COUNT   = '1'
$env:GIT_CONFIG_KEY_0   = 'safe.directory'
$env:GIT_CONFIG_VALUE_0 = '*'

function Step([string]$Message) {
    $line = '{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $Message
    Add-Content -LiteralPath $Status -Value $line
    Write-Host "==> $Message" -ForegroundColor Cyan
}

# Runs a program with its output in logs\<name>.out.txt / .err.txt and fails on a non-zero exit code.
function Invoke-Logged {
    param(
        [string]$Name,
        [string]$FilePath,
        [string]$Arguments,
        [string]$WorkingDirectory = $Work,
        [switch]$IgnoreExitCode
    )
    Step $Name
    $safe = ($Name -replace '[^A-Za-z0-9]+', '_').Trim('_')
    if ($safe.Length -gt 60) { $safe = $safe.Substring(0, 60) }
    $out = Join-Path $Logs "$safe.out.txt"
    $err = Join-Path $Logs "$safe.err.txt"
    $p = Start-Process -FilePath $FilePath -ArgumentList $Arguments -WorkingDirectory $WorkingDirectory `
                       -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    $null = $p.Handle   # keep the handle so ExitCode is readable after the process ends
    # Wait for this process only. Start-Process -Wait would also wait for helpers that compilers leave
    # running for minutes after they finish (mspdbsrv, vctip).
    # Every 30 seconds a heartbeat line goes to build-status.txt: minutes elapsed, output size and, while
    # compiling, Ninja's [done/total] counter. A step that prints nothing for 5 minutes gets a STALLED?
    # line, so a frozen step shows up in the status file instead of looking busy.
    $started  = Get-Date
    $lastSize = -1
    $lastGrow = $started
    $warned   = $false
    while (-not $p.WaitForExit(30000)) {
        # A heartbeat problem must never fail the build: anything that goes wrong here is skipped.
        try {
            $size     = 0
            $progress = ''
            try {
                foreach ($f in $out, $err) {
                    if (Test-Path -LiteralPath $f) { $size += (Get-Item -LiteralPath $f).Length }
                }
                $tail = (Get-Content -LiteralPath $out -Tail 5 -ErrorAction Stop) -join "`n"
                $counters = [regex]::Matches($tail, '\[\d+/\d+\]')
                if ($counters.Count -gt 0) { $progress = ", ninja $($counters[$counters.Count - 1].Value)" }
            } catch { }
            if ($size -ne $lastSize) { $lastSize = $size; $lastGrow = Get-Date; $warned = $false }
            $minutes = ((Get-Date) - $started).TotalMinutes
            $lines = @('{0:yyyy-MM-dd HH:mm:ss}  ... {1}: {2:N1} min, {3:N0} KB of output{4}' -f (Get-Date), $Name, $minutes, ($size / 1KB), $progress)
            if (-not $warned -and ((Get-Date) - $lastGrow).TotalMinutes -ge 5) {
                $warned = $true
                $lines += '{0:yyyy-MM-dd HH:mm:ss}  STALLED?  {1}: no new output for 5 minutes' -f (Get-Date), $Name
                Write-Host "Step '$Name' has printed nothing for 5 minutes." -ForegroundColor Yellow
            }
            Add-Content -LiteralPath $Status -Value $lines
        } catch { }
    }
    $p.WaitForExit()
    if (-not $IgnoreExitCode -and $p.ExitCode -ne 0) {
        throw "$Name failed with exit code $($p.ExitCode). See $out and $err"
    }
}

function Get-VerifiedFile([string]$Url, [string]$Dest, [string]$Sha256) {
    $want = $Sha256.ToUpperInvariant()
    if ((Test-Path -LiteralPath $Dest) -and ((Get-FileHash -LiteralPath $Dest -Algorithm SHA256).Hash -eq $want)) { return }
    Step "Downloading $(Split-Path $Url -Leaf)"
    Invoke-WebRequest -Uri $Url -OutFile $Dest -UseBasicParsing
    $got = (Get-FileHash -LiteralPath $Dest -Algorithm SHA256).Hash
    if ($got -ne $want) {
        Remove-Item -LiteralPath $Dest -Force
        throw "SHA-256 mismatch for $Dest (expected $want, got $got)"
    }
}

function Update-PathFromRegistry {
    $machine  = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user     = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user"
}

# True when the command exists and is not a Microsoft Store placeholder.
function Test-RealCommand([string]$Name) {
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    return [bool]($cmd -and ($cmd.Source -notlike '*\WindowsApps\*'))
}

function Get-VsWithClang {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere)) { return $null }
    $found = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 `
                 Microsoft.VisualStudio.Component.VC.Llvm.Clang -property installationPath
    if ($found) { return ($found | Select-Object -First 1).Trim() }
    return $null
}

# Only one build at a time: a second window would clone and compile into the same folders. The lock is
# an exclusively opened file, released when this script ends or its window closes.
try {
    $buildLock = [System.IO.File]::Open((Join-Path $Osprey 'build.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
} catch {
    Write-Host 'Another Osprey build is already running in another window. Close this window.' -ForegroundColor Yellow
    return
}

try {
    Set-Content -LiteralPath $Status -Value ('{0:yyyy-MM-dd HH:mm:ss}  START Osprey build' -f (Get-Date))
    if ($InRepo) {
        Step "Source: the Osprey clone in $Src"
    } elseif (-not (Test-Path -LiteralPath $Patch)) {
        throw "Osprey patch not found: $Patch (or run the copy of this script inside a clone of the Osprey repository)"
    }

    # --- 1. Git and Visual Studio Build Tools ---------------------------------------------------------
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if (-not $winget) { throw 'winget is missing. Install "App Installer" from the Microsoft Store, then run this script again.' }
    $wingetCommon = '--exact --source winget --accept-package-agreements --accept-source-agreements --disable-interactivity'

    if (-not (Test-RealCommand git)) {
        Invoke-Logged 'Install Git' $winget.Source "install --id Git.Git $wingetCommon --silent" -IgnoreExitCode
        Update-PathFromRegistry
        if (-not (Test-RealCommand git)) { $env:Path = "$env:ProgramFiles\Git\cmd;$env:Path" }
        if (-not (Test-RealCommand git)) { throw 'Git was not found after installation. See logs\Install_Git.*.txt' }
    }
    $git = (Get-Command git | Select-Object -First 1).Source
    Step "Git: $git"

    # SPIRV-Tools runs Python scripts while CMake configures it.
    $python = Get-Command python -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*\WindowsApps\*' } | Select-Object -First 1
    if (-not $python) {
        Invoke-Logged 'Install Python 3.12' $winget.Source "install --id Python.Python.3.12 $wingetCommon --scope machine --silent" -IgnoreExitCode
        Update-PathFromRegistry
        $python = Get-Command python -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike '*\WindowsApps\*' } | Select-Object -First 1
    }
    $pythonExe = if ($python) { $python.Source } else { Join-Path $env:ProgramFiles 'Python312\python.exe' }
    if (-not (Test-Path -LiteralPath $pythonExe)) { throw 'Python was not found after installation. See logs\Install_Python*.txt' }
    Step "Python: $pythonExe"

    $vs = Get-VsWithClang
    if (-not $vs) {
        $vsOverride = '--wait --quiet --norestart --nocache ' +
                      '--add Microsoft.VisualStudio.Workload.VCTools --includeRecommended ' +
                      '--add Microsoft.VisualStudio.Component.VC.Llvm.Clang ' +
                      '--add Microsoft.VisualStudio.Component.VC.Llvm.ClangToolset ' +
                      '--add Microsoft.VisualStudio.Component.VC.CMake.Project'
        Invoke-Logged 'Install Visual Studio 2022 Build Tools with Clang (several GB, 10-30 minutes)' `
            $winget.Source "install --id Microsoft.VisualStudio.2022.BuildTools $wingetCommon --override `"$vsOverride`"" -IgnoreExitCode
        $vs = Get-VsWithClang
        if (-not $vs) { throw 'Visual Studio Build Tools with Clang was not found after installation. See logs\Install_Visual_Studio*.txt' }
    }
    Step "Visual Studio: $vs"

    # --- 2. glslang, aqtinstall, Qt ----------------------------------------------------------------------
    $glslangZip = Join-Path $Toolchain 'glslang-16.7.0-windows-x86_64-release.zip'
    $glslangDir = Join-Path $Toolchain 'glslang'
    Get-VerifiedFile 'https://github.com/KhronosGroup/glslang/releases/download/16.7.0/glslang-16.7.0-windows-x86_64-release.zip' `
        $glslangZip '33ac52645145fe2f31f4d7bd451d9b5b8843a38d43efb8945aab49cc9fe28ae1'
    if (-not (Test-Path -LiteralPath $glslangDir)) { Expand-Archive -LiteralPath $glslangZip -DestinationPath $glslangDir -Force }
    # Windows PowerShell ignores -Include together with -LiteralPath, so filter by name instead.
    $glslangExe = Get-ChildItem -LiteralPath $glslangDir -Recurse -File |
        Where-Object { $_.Name -eq 'glslangValidator.exe' -or $_.Name -eq 'glslang.exe' } | Select-Object -First 1
    if (-not $glslangExe) { throw 'No glslang executable found in the glslang archive' }
    Step "glslang: $($glslangExe.FullName)"

    $aqt = Join-Path $Toolchain 'aqt.exe'
    Get-VerifiedFile 'https://github.com/miurahr/aqtinstall/releases/download/v3.3.0/aqt.exe' `
        $aqt '4f74d4c95c464d238d7e17ec2d9b7f22a7c333f0f5270a62584e2b47fc765150'
    $qtRoot   = Join-Path $Toolchain 'Qt'
    $qtPrefix = Join-Path $qtRoot "$QtVersion\msvc2022_64"
    if (-not (Test-Path -LiteralPath (Join-Path $qtPrefix 'bin\windeployqt.exe'))) {
        Invoke-Logged "Install Qt $QtVersion msvc2022_64" $aqt "install-qt windows desktop $QtVersion win64_msvc2022_64 --outputdir `"$qtRoot`"" -WorkingDirectory $Toolchain
    }
    Step "Qt: $qtPrefix"

    # --- 3. Official AnyPS5 release, RPCSX source -------------------------------------------------------
    if ($installOthers) {
        $any = Join-Path $Root 'AnyPS5'
        New-Item -ItemType Directory -Force -Path $any | Out-Null
        $anyBase = 'https://github.com/boykopovar/AnyPS5/releases/download/v0.1.5'
        $prxZip  = Join-Path $Downloads 'prx-windows-v0.1.5.zip'
        Get-VerifiedFile "$anyBase/prx-windows-v0.1.5.zip" $prxZip 'd026931807f977d9ce21d07bcecd8dd229e652ec849414ac69cefcab4cc96a57'
        Get-VerifiedFile "$anyBase/relinker-v0.1.5.exe" (Join-Path $any 'relinker-v0.1.5.exe') '541fa50fb7255be93111b72ebe5c320f3ccb936905f8f522914f233177ca17e7'
        Get-VerifiedFile "$anyBase/USAGE.md" (Join-Path $any 'USAGE.md') '68fbb88e184acf41dc36003e7e140d05dce1d6bf98fcaaa6e58acb7a7d36e3dd'
        Get-VerifiedFile "$anyBase/INPUT_MAPPING.md" (Join-Path $any 'INPUT_MAPPING.md') '33dee7935a5494f946ed029498621d6aabd92e08b970637a4e1a3606d2a49d38'
        if (-not (Test-Path -LiteralPath (Join-Path $any 'libs'))) {
            Step 'Extracting AnyPS5 PRX libraries'
            Expand-Archive -LiteralPath $prxZip -DestinationPath $any -Force
        }

        $rpcsx = Join-Path $Root 'RPCSX'
        if (-not (Test-Path -LiteralPath $rpcsx)) {
            try {
                Step 'Downloading RPCSX source (reference only: RPCSX runs on Linux or WSL2, not natively on Windows)'
                $rpcsxZip = Join-Path $Downloads 'rpcsx-master-source.zip'
                Invoke-WebRequest -Uri 'https://github.com/RPCSX/rpcsx/archive/refs/heads/master.zip' -OutFile $rpcsxZip -UseBasicParsing
                Expand-Archive -LiteralPath $rpcsxZip -DestinationPath $rpcsx -Force
            } catch {
                Step "RPCSX source skipped: $($_.Exception.Message)"
            }
        }
    }

    # --- 4. Osprey source: this clone, or KytyPS5 at the pinned tag + the Osprey patch -----------------
    if ($InRepo) {
        Invoke-Logged 'Fetch the submodules' $git "-C `"$Src`" -c core.longpaths=true submodule update --init --recursive --jobs 8"
    } elseif (-not (Test-Path -LiteralPath (Join-Path $Src '.git'))) {
        Invoke-Logged "Clone KytyPS5 $UpstreamTag with submodules" $git `
            "-c core.longpaths=true clone -c core.autocrlf=false -c core.longpaths=true --depth 1 --branch $UpstreamTag --recurse-submodules --shallow-submodules --jobs 8 $UpstreamRepo `"$Src`""
    }
    # Re-apply the patch whenever its file changed since the last run, starting from the upstream tag.
    if (-not $InRepo) {
        $patchHash   = (Get-FileHash -LiteralPath $Patch -Algorithm SHA256).Hash
        $stampFile   = Join-Path $Src '.osprey-patch.sha256'
        $appliedHash = ''
        if (Test-Path -LiteralPath $stampFile) { $appliedHash = (Get-Content -LiteralPath $stampFile -Raw).Trim() }
        if ($appliedHash -ne $patchHash) {
            if (Test-Path -LiteralPath (Join-Path $Src '.git\rebase-apply')) { & $git -C $Src am --abort }
            Invoke-Logged 'Reset the source to the upstream tag' $git "-C `"$Src`" reset --hard $UpstreamTag"
            Invoke-Logged 'Apply the Osprey patch' $git "-C `"$Src`" -c user.name=Osprey -c user.email=osprey@localhost am --keep-cr `"$Patch`""
            Set-Content -LiteralPath $stampFile -Value $patchHash
        }
    }

    # --- 5. Configure, build, install --------------------------------------------------------------------
    Step 'Loading the Visual Studio x64 developer environment'
    # A helper .cmd at a path without spaces avoids cmd.exe quoting problems with "Program Files (x86)".
    $vcvars  = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
    $envCmd  = Join-Path $Toolchain 'vsenv.cmd'
    $envFile = Join-Path $Toolchain 'vsenv.txt'
    Set-Content -LiteralPath $envCmd -Encoding ASCII -Value @(
        "@call `"$vcvars`" >nul 2>&1",
        "@set > `"$envFile`""
    )
    & cmd.exe /d /c $envCmd
    if (-not (Test-Path -LiteralPath $envFile)) { throw "Could not load the Visual Studio environment from $vcvars" }
    $envDump = Get-Content -LiteralPath $envFile
    foreach ($line in $envDump) {
        if ($line -match '^([^=]+)=(.*)$') { [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process') }
    }
    $env:Path = (Join-Path $vs 'VC\Tools\Llvm\x64\bin') + ';' + $glslangExe.DirectoryName + ';' + $env:Path
    foreach ($tool in 'cmake', 'ninja', 'clang-cl') {
        if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool was not found after loading the Visual Studio environment" }
    }
    $cmake = (Get-Command cmake | Select-Object -First 1).Source

    $configure = @(
        "-S `"$Src`"", "-B `"$Build`"", '-G Ninja',
        '-DCMAKE_BUILD_TYPE=Release',
        '-DCMAKE_C_COMPILER=clang-cl', '-DCMAKE_CXX_COMPILER=clang-cl',
        "-DCMAKE_PREFIX_PATH=`"$qtPrefix`"",
        "-DPython3_EXECUTABLE=`"$pythonExe`"",
        "-DKYTY_GLSLANG_VALIDATOR=`"$($glslangExe.FullName)`"",
        '-DKYTY_BUILD_ORIGIN=Fork', '-DKYTY_BUILD_REPOSITORY=Osprey',
        '-DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF'
    ) -join ' '
    Invoke-Logged 'Configure Osprey' $cmake $configure
    # About 1.5 GB of RAM per compiler job: Ninja's default (cores + 2) can run a 16 GB laptop out of memory.
    $ramGB = [math]::Floor((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $jobs  = [math]::Max(2, [math]::Min([Environment]::ProcessorCount, [math]::Floor($ramGB / 1.5)))
    Invoke-Logged "Build Osprey (clang-cl + Ninja, $jobs jobs)" $cmake "--build `"$Build`" --target launcher --parallel $jobs"
    Invoke-Logged 'Install Osprey' $cmake "--install `"$Build`" --prefix `"$Install`""

    $launcher = Join-Path $Install 'kyty_launcher.exe'
    $emulator = Join-Path $Install 'kyty_emulator.exe'
    foreach ($f in $launcher, $emulator) { if (-not (Test-Path -LiteralPath $f)) { throw "The build finished but $f is missing" } }

    if (-not $NoShortcut) {
        $shell    = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Osprey.lnk'))
        $shortcut.TargetPath       = $launcher
        $shortcut.WorkingDirectory = $Install
        $shortcut.Description      = 'Osprey: PS5 emulator based on KytyPS5'
        $shortcut.Save()
    }

    if ($Tests) {
        Invoke-Logged "Build the CPU instruction tests ($jobs jobs)" $cmake "--build `"$Build`" --target virtual_memory_allocation_tests --parallel $jobs"
        $testExe = Join-Path $Build 'virtual_memory_allocation_tests.exe'
        Invoke-Logged 'Run the CPU instruction tests' $testExe '--cpu-extensions-only' -WorkingDirectory $Build
        Step 'TESTS PASSED  CPU instruction tests (see logs\Run_the_CPU_instruction_tests.out.txt)'
    }

    Step "DONE  Osprey is installed in $Install"
}
catch {
    Step "FAILED  $($_.Exception.Message)"
    Write-Host $_.ScriptStackTrace -ForegroundColor Red
    Write-Host 'Run Build-Osprey.cmd (or this script) again to continue: finished steps are skipped.' -ForegroundColor Yellow
}
finally {
    [void][Osprey.Power]::SetThreadExecutionState([uint32]2147483648)   # ES_CONTINUOUS: allow sleep again
    $buildLock.Dispose()
}
