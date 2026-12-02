param(
    [Parameter(Mandatory)]
    [ValidateLength(1, 120)]
    [string]$CorreoUsuario
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Configuracion-Local.ps1')
$config = Get-ConfiguracionLocal
$ruta = Join-Path (Split-Path -Parent $PSScriptRoot) 'database/demo/01_ejemplos.sql'
$conexion = [System.Data.SqlClient.SqlConnection]::new($config.ConnectionString)

try {
    $conexion.Open()
    $consulta = $conexion.CreateCommand()
    $consulta.CommandText = [IO.File]::ReadAllText($ruta)
    $consulta.Parameters.Add('@Correo', [System.Data.SqlDbType]::NVarChar, 120).Value = $CorreoUsuario.Trim()
    $null = $consulta.ExecuteNonQuery()
    Write-Host 'Ejemplos de catálogo, reseña y lista comprobados en la base de demo.'
}
catch {
    $errorSql = $_.Exception.GetBaseException()
    if ($errorSql.Number -in 51200, 51201) { throw $errorSql.Message }
    throw 'No se pudieron cargar los ejemplos. Comprueba que la base de demo esté preparada y accesible.'
}
finally {
    $conexion.Dispose()
}
