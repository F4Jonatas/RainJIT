
<#
.SYNOPSIS
	Release post-build step.
.DESCRIPTION
	Copies the built DLL to dist/<arch>. For the RainJIT plugin it also installs
	the DLL in the Rainmeter plugins folder and restarts Rainmeter, using the
	paths in .vscode/scripts/.env.
	The Lua module projects share this script and are only copied to dist.
.NOTES
	License: GPL v2.0
#>
param (
	# Full path to the compiled RainJIT.dll produced by the build system
	[Parameter(Mandatory = $true)]
	[string]$BuildFile,
	[Parameter(Mandatory = $true)]
	[string]$BuildArch,
	[Parameter(Mandatory = $true)]
	[string]$Projec
)


# Machine field of a PE file (0x8664 = x64, 0x14C = x86).
function Get-PeMachine([string]$Path) {
	$reader = [System.IO.BinaryReader]::new([System.IO.File]::OpenRead($Path))

	try {
		$reader.BaseStream.Position = 0x3C
		$reader.BaseStream.Position = $reader.ReadInt32() + 4
		return $reader.ReadUInt16()
	}
	finally {
		$reader.Dispose()
	}
}


$distDir = Resolve-Path "$PSScriptRoot/../../dist/$BuildArch"


Write-Host ""
Write-Host "`n[$Projec Post-Build]"

# Verify that the build artifact exists
if ( -not ( Test-Path $BuildFile )) {
	Write-Host "[$Projec Post-Build] -> Build file not found:"
	Write-Host "[$Projec Post-Build] -> $BuildFile"
	Write-Host "[$Projec Post-Build]`n"
	exit
}


Write-Host "[$Projec Post-Build] -> Copying $Projec.dll to Dist directory..."

Copy-Item `
	-Path $BuildFile `
	-Destination (Join-Path $distDir "$Projec.dll") `
	-Force

Write-Host "[$Projec Post-Build] -> Plugin successfully copied."


# Only the plugin is installed in Rainmeter
if ( $Projec -ne "RainJIT" ) {
	Write-Host "[$Projec Post-Build]`n"
	exit
}


. "$PSScriptRoot/dotenv.ps1"
[dotenv]::read("$PSScriptRoot/../../.vscode/scripts/.env")

$rainmeter = if ( $env:RAINMETER_PATH ) { Join-Path $env:RAINMETER_PATH "Rainmeter.exe" }

if (
	-not $env:PLUGIN_PATH -or
	-not $rainmeter -or
	-not (Test-Path $env:PLUGIN_PATH) -or
	-not (Test-Path $rainmeter)
) {
	Write-Host "[$Projec Post-Build] -> Not installed: invalid PLUGIN_PATH or RAINMETER_PATH."
}

# A DLL of another architecture would make every skin fail with error 193
elseif ( (Get-PeMachine $BuildFile) -ne (Get-PeMachine $rainmeter) ) {
	Write-Host "[$Projec Post-Build] -> Not installed: $BuildArch does not match the installed Rainmeter."
}

else {
	Write-Host "[$Projec Post-Build] -> Stopping Rainmeter process..."
	Get-Process -Name "Rainmeter" -ErrorAction SilentlyContinue | Stop-Process -Force

	$timeout = 10
	while ( (Get-Process -Name "Rainmeter" -ErrorAction SilentlyContinue) -and $timeout -gt 0 ) {
		Start-Sleep -Seconds 1
		$timeout--
	}

	if ( Get-Process -Name "Rainmeter" -ErrorAction SilentlyContinue ) {
		Write-Host "[$Projec Post-Build] -> Not installed: Rainmeter did not close."
	}
	else {
		Copy-Item `
			-Path $BuildFile `
			-Destination (Join-Path $env:PLUGIN_PATH "$Projec.dll") `
			-Force

		Write-Host "[$Projec Post-Build] -> Installed. Starting Rainmeter..."
		Start-Process $rainmeter
	}
}


Write-Host "[$Projec Post-Build]`n"
