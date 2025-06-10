param()

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = (Resolve-Path (Join-Path $scriptDir "..\\..")).Path
$buildXml = Join-Path $scriptDir "HLBuild.xml"
$outputDir = Join-Path $repoRoot "lib\\Windows64"
$outputHdll = Join-Path $outputDir "graphaxe_video.hdll"
$outputLib = Join-Path $outputDir "graphaxe_video.lib"
$outputExp = Join-Path $outputDir "graphaxe_video.exp"

$sourceFiles = @(
	$buildXml,
	(Join-Path $scriptDir "NativeVideoBackend.h"),
	(Join-Path $repoRoot "src\\graphaxe\\video\\_internal\\NativeVideoBackend.cpp"),
	(Join-Path $repoRoot "src\\graphaxe\\video\\_internal\\NativeVideoBackendWindows.cpp"),
	(Join-Path $repoRoot "src\\graphaxe\\video\\_internal\\NativeVideoBackendApple.mm"),
	(Join-Path $repoRoot "src\\graphaxe\\video\\_internal\\NativeVideoBackendAndroid.cpp"),
	(Join-Path $repoRoot "src\\graphaxe\\video\\_internal\\NativeVideoBackendGStreamer.cpp"),
	(Join-Path $repoRoot "src\\graphaxe\\video\\_internal\\NativeVideoBackendHL.cpp"),
	(Join-Path $scriptDir "BuildHashLinkVideo.hx"),
	$MyInvocation.MyCommand.Path
)

function Get-HaxelibPath([string]$name)
{
	$lines = & haxelib path $name 2>$null
	foreach ($line in $lines)
	{
		if ([string]::IsNullOrWhiteSpace($line)) { continue }
		if ($line.StartsWith("-")) { continue }
		if (Test-Path $line)
		{
			$resolved = (Resolve-Path $line).Path
			if ((Split-Path -Leaf $resolved) -ieq "src")
			{
				return (Split-Path -Parent $resolved)
			}
			return $resolved
		}
	}

	throw "Unable to resolve haxelib path for '$name'."
}

$limePath = Get-HaxelibPath "lime"

$needsBuild = -not ((Test-Path $outputHdll) -and (Test-Path $outputLib))
if (-not $needsBuild)
{
	$targetTime = (Get-Item $outputHdll).LastWriteTimeUtc
	foreach ($source in $sourceFiles)
	{
		if ((Get-Item $source).LastWriteTimeUtc -gt $targetTime)
		{
			$needsBuild = $true
			break
		}
	}
}

if (-not $needsBuild)
{
	Write-Host "graphaxe_video.hdll is up to date."
	exit 0
}

New-Item -ItemType Directory -Force -Path $outputDir | Out-Null

foreach ($artifact in @($outputHdll, $outputLib, $outputExp))
{
	if (Test-Path $artifact)
	{
		Remove-Item -LiteralPath $artifact -Force
	}
}

$arguments = @(
	"run",
	"hxcpp",
	$buildXml,
	"-DLIME_PATH=$limePath",
	"-DGRAPHAXE_ROOT=$repoRoot"
)

& haxelib @arguments
if ($LASTEXITCODE -ne 0)
{
	throw "Failed to build HashLink video hdll."
}

if (-not (Test-Path $outputLib))
{
	Set-Content -LiteralPath $outputLib -NoNewline -Value ""
}
