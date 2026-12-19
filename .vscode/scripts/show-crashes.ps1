<#
.SYNOPSIS
Exibe no terminal os eventos de crash (ID 1000/1001) do processo especificado.
#>
param(
	[Parameter(Mandatory=$true)]
	[string]$ProcessName
)

$ErrorActionPreference = 'SilentlyContinue'

# Busca os eventos de Application Error
$events = Get-WinEvent -FilterHashtable @{
	LogName = 'Application'
	ID      = 1000, 1001
} | Where-Object { $_.Message -match $ProcessName } | Sort-Object TimeCreated -Descending

if (-not $events) {
	Write-Host "Nenhum crash encontrado para '$ProcessName'." -ForegroundColor Green
	return
}

Write-Host "=== Crashes encontrados para '$ProcessName' ===" -ForegroundColor Cyan
Write-Host ""

foreach ($evt in $events) {
	# Define cores com base no nível do evento (Erro = Vermelho, Crítico = Vermelho Escuro)
	$levelColor = if ($evt.Level -eq 1) { 'DarkRed' } else { 'Red' }

	Write-Host "Data/Hora : " -NoNewline; Write-Host $evt.TimeCreated -ForegroundColor $levelColor
	Write-Host "Nível     : " -NoNewline; Write-Host $evt.LevelDisplayName -ForegroundColor $levelColor
	Write-Host "Event ID  : " -NoNewline; Write-Host $evt.Id -ForegroundColor Yellow
	Write-Host "Resumo    : " -NoNewline; Write-Host ($evt.Message -split "`n")[0] -ForegroundColor Gray
	Write-Host "----------------------------------------" -ForegroundColor DarkGray
}
