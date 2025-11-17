param(
    [string]$OutputPath = "docs/api",
    [switch]$KeepTemp
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = Split-Path -Parent $scriptDir

function Require-Command {
    param([string]$Name)

    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required command '$Name' was not found on PATH."
    }
}

function Run-Step {
    param(
        [string]$Description,
        [scriptblock]$Command
    )

    Write-Host "==> $Description"
    & $Command
}

Require-Command "haxe"
Require-Command "neko"

Push-Location $repoRoot

try {
    $resolvedRepoRoot = [System.IO.Path]::GetFullPath($repoRoot).TrimEnd('\', '/')
    $resolvedOutputPath = if ([System.IO.Path]::IsPathRooted($OutputPath)) {
        [System.IO.Path]::GetFullPath($OutputPath)
    }
    else {
        [System.IO.Path]::GetFullPath((Join-Path $repoRoot $OutputPath))
    }
    $resolvedOutputPath = $resolvedOutputPath.TrimEnd('\', '/')

    if ($resolvedOutputPath -eq $resolvedRepoRoot) {
        throw "Refusing to clean docs output because it resolves to the repository root."
    }

    if (Test-Path -LiteralPath $resolvedOutputPath) {
        Run-Step "Cleaning $OutputPath" {
            Remove-Item -LiteralPath $resolvedOutputPath -Recurse -Force
        }
    }

    Run-Step "Compiling tools/build-docs.n" {
        haxe .\tools\build-docs.hxml
    }

    $nekoArgs = @(".\tools\build-docs.n", "--output", $OutputPath)
    if ($KeepTemp) {
        $nekoArgs += "--keep-temp"
    }

    Run-Step "Running tools/build-docs.n" {
        neko @nekoArgs
    }
}
finally {
    Pop-Location
}
