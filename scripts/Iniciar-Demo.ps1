param([switch]$Pruebas)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Configuracion-Local.ps1')
$null = Get-ConfiguracionLocal -Pruebas:$Pruebas

$puerto = if ($Pruebas) { 5187 } else { 5186 }
$proyecto = Join-Path (Split-Path -Parent $PSScriptRoot) 'src/ResenasContenidoDigitalWeb'
dotnet run --project $proyecto --no-launch-profile -- --environment Development --urls "http://127.0.0.1:$puerto"
if ($LASTEXITCODE -ne 0) { throw 'La aplicación no pudo iniciarse. Revisa la salida de dotnet.' }
