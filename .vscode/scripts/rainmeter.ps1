<#
.SYNOPSIS
	Sends Rainmeter commands from VS Code.
.DESCRIPTION
	load, unload and refresh act on the skin that owns the file open in the editor.
	log opens the Rainmeter log. package stages the plugin DLLs and opens the
	Manage window, where the .rmskin package is created (Rainmeter has no
	documented command line for the Skin Packager).
.PARAMETER Action
	load, unload, refresh, log or package.
.PARAMETER File
	Full path of the file open in the editor. Required by load, unload and refresh.
.PARAMETER DryRun
	Show what would be done without doing it.
.NOTES
	Author:  F4Jonatas
	License: GPL v2.0
.LINK
	https://docs.rainmeter.net/manual/bangs/
#>
param(
	[Parameter(Mandatory = $true)]
	[ValidateSet('load', 'unload', 'refresh', 'log', 'package')]
	[string]$Action,

	[string]$File,

	[switch]$DryRun
)

$ErrorActionPreference = 'Stop'

. "$PSScriptRoot/../../assets/scripts/dotenv.ps1"
[dotenv]::read("$PSScriptRoot/.env")


function Stop-WithMessage([string]$Message) {
	Write-Host $Message -ForegroundColor Red
	exit 1
}


function Send-Bang([string]$Bang) {
	$exe = Join-Path "$env:RAINMETER_PATH" 'Rainmeter.exe'

	if (-not $env:RAINMETER_PATH -or -not (Test-Path -LiteralPath $exe)) {
		Stop-WithMessage "Rainmeter.exe não encontrado. Rode a task 'Config Project'."
	}

	Write-Host "Rainmeter $Bang"

	if (-not $DryRun) {
		Start-Process -FilePath $exe -ArgumentList $Bang
	}
}


# Folders inside the Rainmeter skins folder that are links (up to two levels),
# used to translate a repository path into a config name.
function Get-SkinLinks([string]$Root) {
	$folders = @(Get-ChildItem -LiteralPath $Root -Directory -Force)
	$folders += @($folders | Where-Object { -not $_.LinkType } |
		ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Directory -Force })

	foreach ($folder in $folders) {
		if ($folder.LinkType) {
			[pscustomobject]@{
				Config = $folder.FullName.Substring($Root.Length + 1)
				Target = "$($folder.Target | Select-Object -First 1)".TrimEnd('\')
			}
		}
	}
}


# Config name of a folder, or $null when Rainmeter cannot see it.
function Get-ConfigName([string]$Folder, [string]$Root, $Links) {
	if ($Folder.StartsWith("$Root\", [StringComparison]::OrdinalIgnoreCase)) {
		return $Folder.Substring($Root.Length + 1)
	}

	$best = $null

	foreach ($link in $Links) {
		$inside = $Folder.Equals($link.Target, [StringComparison]::OrdinalIgnoreCase) -or
			$Folder.StartsWith("$($link.Target)\", [StringComparison]::OrdinalIgnoreCase)

		if ($inside -and (-not $best -or $link.Target.Length -gt $best.Target.Length)) {
			$best = $link
		}
	}

	if ($best) {
		return $best.Config + $Folder.Substring($best.Target.Length)
	}

	return $null
}


# Nearest folder with a skin (.ini) above the file, ignoring @Resources.
function Find-Skin([string]$Path) {
	if (-not $env:SKINS_PATH -or -not (Test-Path -LiteralPath $env:SKINS_PATH)) {
		Stop-WithMessage "Pasta de skins não encontrada. Rode a task 'Config Project'."
	}

	$root   = (Get-Item -LiteralPath $env:SKINS_PATH).FullName.TrimEnd('\')
	$links  = @(Get-SkinLinks $root)
	$full   = (Get-Item -LiteralPath $Path).FullName
	$folder = Split-Path -Parent $full

	if ($folder -match '^(.*?)\\@Resources(\\|$)') {
		$folder = $Matches[1]
	}

	while ($folder) {
		$config = Get-ConfigName $folder $root $links

		if (-not $config) {
			break
		}

		$skins = @(Get-ChildItem -LiteralPath $folder -Filter '*.ini' -File |
			Where-Object { $_.Name -ne 'desktop.ini' })

		if ($skins.Count -gt 0) {
			# The open .ini wins, then skin.ini, then the only one.
			# Otherwise Rainmeter picks the next variant.
			$ini = $skins | Where-Object { $_.FullName -eq $full } | Select-Object -First 1
			if (-not $ini) { $ini = $skins | Where-Object { $_.Name -eq 'skin.ini' } | Select-Object -First 1 }
			if (-not $ini -and $skins.Count -eq 1) { $ini = $skins[0] }

			return [pscustomobject]@{ Config = $config; Ini = $ini.Name }
		}

		$folder = Split-Path -Parent $folder
	}

	Stop-WithMessage "Nenhuma skin do Rainmeter encontrada para: $Path"
}


switch ($Action) {
	'log' {
		Send-Bang '!About Log'
	}

	'package' {
		# The packager pairs the DLLs by swapping '32bit' and '64bit' in the folder name.
		$stage = Join-Path $env:TEMP 'RainJIT-rmskin'

		foreach ($arch in @{ x86 = '32bit'; x64 = '64bit' }.GetEnumerator()) {
			$source = Join-Path $PSScriptRoot "../../dist/$($arch.Key)/RainJIT.dll"

			if (-not (Test-Path -LiteralPath $source)) {
				Stop-WithMessage "DLL não encontrada: dist/$($arch.Key)/RainJIT.dll (compile em Release)."
			}

			$target = Join-Path $stage $arch.Value
			$dll    = Get-Item -LiteralPath $source

			Write-Host ("{0}: {1} ({2:dd/MM/yyyy HH:mm})" -f $arch.Value, $dll.FullName, $dll.LastWriteTime)

			if (-not $DryRun) {
				New-Item -ItemType Directory -Force -Path $target | Out-Null
				Copy-Item -LiteralPath $source -Destination $target -Force
			}
		}

		Write-Host ""
		Write-Host "No Manage, clique em 'Create .rmskin package'."
		Write-Host "Em 'Add plugin', escolha: $(Join-Path $stage '64bit\RainJIT.dll')"

		Send-Bang '!Manage'
	}

	default {
		if (-not $File -or -not (Test-Path -LiteralPath $File -PathType Leaf)) {
			Stop-WithMessage 'Abra um arquivo da skin no editor.'
		}

		$skin = Find-Skin $File

		switch ($Action) {
			'load' {
				$bang = '!ActivateConfig "{0}"' -f $skin.Config
				if ($skin.Ini) { $bang += ' "{0}"' -f $skin.Ini }
			}
			'unload'  { $bang = '!DeactivateConfig "{0}"' -f $skin.Config }
			'refresh' { $bang = '!Refresh "{0}"' -f $skin.Config }
		}

		Send-Bang $bang
	}
}
