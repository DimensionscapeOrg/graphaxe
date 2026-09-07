param(
    [string]$DocsOutputPath = ".tmp-smoke-docs/api",
    [switch]$KeepDocsOutput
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
    # Native commands do not stop the script on failure, so check their exit codes.
    $global:LASTEXITCODE = 0
    & $Command
    if ($LASTEXITCODE -ne 0) {
        throw "$Description failed with exit code $LASTEXITCODE."
    }
}

Require-Command "haxe"
Require-Command "neko"

Push-Location $repoRoot

try {
    $resolvedDocsOutputPath = if ([System.IO.Path]::IsPathRooted($DocsOutputPath)) {
        [System.IO.Path]::GetFullPath($DocsOutputPath)
    }
    else {
        [System.IO.Path]::GetFullPath((Join-Path $repoRoot $DocsOutputPath))
    }

    $docsOutputRoot = Split-Path -Parent $resolvedDocsOutputPath

    if ($docsOutputRoot -eq [System.IO.Path]::GetFullPath($repoRoot)) {
        throw "Refusing to use the repository root as the smoke docs output directory."
    }

    if (Test-Path -LiteralPath $docsOutputRoot) {
        Run-Step "Cleaning previous smoke docs output" {
            Remove-Item -LiteralPath $docsOutputRoot -Recurse -Force
        }
    }

    Run-Step "Compiling docs builder" {
        haxe .\tools\build-docs.hxml
    }

    Write-Host "==> Building docs smoke output"
    $docsOutput = @(& neko .\tools\build-docs.n --output $resolvedDocsOutputPath)
    $docsOutput | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) {
        throw "Docs build failed with exit code $LASTEXITCODE."
    }

    if (-not (Test-Path -LiteralPath (Join-Path $resolvedDocsOutputPath "index.html"))) {
        throw "Smoke docs build did not produce index.html at $resolvedDocsOutputPath."
    }

    # Only the graphaxe-dox build of dox renders the book; stock dox (as on CI) builds the API reference alone.
    if (($docsOutput -join "`n") -match "Using graphaxe-dox") {
        if (-not (Test-Path -LiteralPath (Join-Path $resolvedDocsOutputPath "book\index.html"))) {
            throw "Smoke docs build did not produce the book landing page at $resolvedDocsOutputPath."
        }
    }
    else {
        Write-Host "Skipping the book check: stock dox builds the API reference only; the book needs graphaxe-dox."
    }

    Run-Step "Building minimal HTML5 sample" {
        haxe -cp src --run gx.tools.Run build --cwd samples/minimal html5
    }

    Run-Step "Building showcase HTML5 sample" {
        haxe -cp src --run gx.tools.Run build --cwd samples/showcase html5
    }
}
finally {
    if (-not $KeepDocsOutput -and (Test-Path -LiteralPath $docsOutputRoot)) {
        Remove-Item -LiteralPath $docsOutputRoot -Recurse -Force
    }

    Pop-Location
}
