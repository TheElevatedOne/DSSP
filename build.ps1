# DSSP: Windows entry point. Loads the Visual Studio x64 build environment and
# runs build.sh with Git Bash. All arguments go to build.sh, e.g.
#
#   powershell -ExecutionPolicy Bypass -File build.ps1 6.3.0
#
# Needs: Visual Studio 2022 or newer with "Desktop development with C++",
# Git for Windows and Python 3.
$ErrorActionPreference = 'Stop'

if (-not $env:VCToolsRedistDir) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path $vswhere)) { throw 'vswhere.exe not found: install Visual Studio with the C++ workload' }
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'No Visual Studio with the C++ x64 tools found' }
    $vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
    Write-Host "==> Loading $vcvars"
    cmd /c "`"$vcvars`" >nul && set" | ForEach-Object {
        if ($_ -match '^([^=]+)=(.*)$') { Set-Item -Path "env:$($Matches[1])" -Value $Matches[2] }
    }
}

$bash = Get-Command bash.exe -ErrorAction SilentlyContinue |
    Where-Object { $_.Source -notmatch 'System32' } | Select-Object -First 1
if ($bash) { $bash = $bash.Source }
else {
    $bash = Join-Path $env:ProgramFiles 'Git\bin\bash.exe'
    if (-not (Test-Path $bash)) { throw 'Git Bash not found: install Git for Windows' }
}

& $bash (Join-Path $PSScriptRoot 'build.sh') @args
exit $LASTEXITCODE
