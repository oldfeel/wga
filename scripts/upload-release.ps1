# 本机 Windows：调用 Git Bash / WSL 执行 upload-release.sh
# 用法:
#   .\scripts\upload-release.ps1
#   $env:DEPLOY_SSH='root@1.2.3.4'; .\scripts\upload-release.ps1
#   .\scripts\upload-release.ps1 -SkipBuild

param(
  [switch]$SkipBuild,
  [string]$DeploySsh = $env:DEPLOY_SSH,
  [string]$DeployDir = $env:DEPLOY_DIR
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $Root

# 默认用本机 ~/.ssh/config 里的 DataKeep 别名（带 IdentityFile）
if (-not $DeploySsh) { $DeploySsh = "DataKeep" }
if (-not $DeployDir) { $DeployDir = "/root/git/wga" }

$env:DEPLOY_SSH = $DeploySsh
$env:DEPLOY_DIR = $DeployDir

$argsList = @()
if ($SkipBuild) { $argsList += "--skip-build" }

function Find-Bash {
  $candidates = @(
    "bash",
    "$env:ProgramFiles\Git\bin\bash.exe",
    "${env:ProgramFiles(x86)}\Git\bin\bash.exe",
    "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe",
    "wsl"
  )
  foreach ($c in $candidates) {
    if ($c -eq "wsl") {
      if (Get-Command wsl -ErrorAction SilentlyContinue) { return @{ Kind = "wsl" } }
      continue
    }
    if ($c -eq "bash") {
      $cmd = Get-Command bash -ErrorAction SilentlyContinue
      if ($cmd) { return @{ Kind = "bash"; Path = $cmd.Source } }
      continue
    }
    if (Test-Path $c) { return @{ Kind = "bash"; Path = $c } }
  }
  return $null
}

$bash = Find-Bash
if (-not $bash) {
  Write-Error "未找到 bash。请安装 Git for Windows 或启用 WSL 后重试。"
}

$scriptUnix = "scripts/upload-release.sh"
if ($bash.Kind -eq "wsl") {
  $wslRoot = (wsl wslpath -a $Root).Trim()
  $extra = ($argsList -join " ")
  Write-Host "==> wsl bash $wslRoot/$scriptUnix $extra"
  wsl bash -lc "cd '$wslRoot' && export DEPLOY_SSH='$DeploySsh' DEPLOY_DIR='$DeployDir' && ./$scriptUnix $extra"
} else {
  Write-Host "==> $($bash.Path) $scriptUnix $($argsList -join ' ')"
  & $bash.Path $scriptUnix @argsList
}
