param(
    [switch]$Pruebas,
    [string]$CorreoAdministrador
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Configuracion-Local.ps1')
$configuracion = Get-ConfiguracionLocal -Pruebas:$Pruebas
$nombreBase = $configuracion.InitialCatalog
$raiz = Split-Path -Parent $PSScriptRoot
$archivos = foreach ($carpeta in 'schema', 'seeds') {
    Get-ChildItem -LiteralPath (Join-Path $raiz "database/$carpeta") -Filter '*.sql' -File | Sort-Object Name
}
$versiones = @($archivos | ForEach-Object { "$($_.Directory.Name)/$($_.Name)" })
$migraciones = @(Get-ChildItem -LiteralPath (Join-Path $raiz 'database/migrations') -Filter '*.sql' -File | Sort-Object Name)
$versionesMigraciones = @($migraciones | ForEach-Object { "migrations/$($_.Name)" })

function Invoke-ScriptsSql($conexion, $lotes) {
    $transaccion = $conexion.BeginTransaction()
    $consulta = $conexion.CreateCommand()
    $consulta.Transaction = $transaccion
    $etapa = 'inicio de transacción'
    try {
        foreach ($archivo in $lotes) {
            $etapa = "$($archivo.Directory.Name)/$($archivo.Name)"
            $sql = [IO.File]::ReadAllText($archivo.FullName)
            foreach ($lote in ($sql -split '(?im)^[ \t]*GO[ \t]*\r?$')) {
                if (![string]::IsNullOrWhiteSpace($lote)) {
                    $consulta.Parameters.Clear()
                    $consulta.CommandText = $lote
                    $null = $consulta.ExecuteNonQuery()
                }
            }
            $consulta.Parameters.Clear()
            $consulta.CommandText = 'INSERT INTO dbo.VersionBase (Script) VALUES (@Script)'
            $consulta.Parameters.Add('@Script', [System.Data.SqlDbType]::VarChar, 120).Value = $etapa
            $null = $consulta.ExecuteNonQuery()
        }
        $transaccion.Commit()
        foreach ($archivo in $lotes) { Write-Host "Aplicado $($archivo.Directory.Name)/$($archivo.Name)" }
    }
    catch {
        $errorSql = $_.Exception.GetBaseException()
        if ($errorSql -is [System.Data.SqlClient.SqlException] -and $errorSql.Number -in 51000, 51001, 51002) {
            throw "Falló ${etapa}. $($errorSql.Message)"
        }
        throw "Falló $etapa ($($errorSql.Number)). Se revirtió esta transacción."
    }
    finally {
        $consulta.Dispose()
        $transaccion.Dispose()
    }
}

$configuracion['Initial Catalog'] = 'master'
$maestra = [System.Data.SqlClient.SqlConnection]::new($configuracion.ConnectionString)
$nueva = $false
try {
    $maestra.Open()
    $consulta = $maestra.CreateCommand()
    $consulta.CommandText = 'SELECT DB_ID(@Base)'
    $consulta.Parameters.Add('@Base', [System.Data.SqlDbType]::NVarChar, 128).Value = $nombreBase
    if ($consulta.ExecuteScalar() -is [DBNull]) {
        # El nombre ya fue limitado al prefijo de la demo o de pruebas y a caracteres alfanuméricos.
        $consulta.CommandText = "CREATE DATABASE [$nombreBase]"
        $null = $consulta.ExecuteNonQuery()
        $nueva = $true
    }
}
catch {
    $errorSql = $_.Exception.GetBaseException()
    throw "No se pudo verificar o crear la base aislada ($($errorSql.Number)). Revisa el acceso a SQL Server y el permiso de creación."
}
finally {
    $maestra.Dispose()
}

$configuracion['Initial Catalog'] = $nombreBase
# El bloqueo de preparación se libera al cerrar la conexión física.
$configuracion['Pooling'] = $false
$conexion = [System.Data.SqlClient.SqlConnection]::new($configuracion.ConnectionString)
try {
    try {
        $conexion.Open()
        $consulta = $conexion.CreateCommand()
        $consulta.CommandText = @"
DECLARE @Resultado int;
EXEC @Resultado = sys.sp_getapplock
    @Resource = N'ResenasDigitales.Preparacion',
    @LockMode = 'Exclusive',
    @LockOwner = 'Session',
    @LockTimeout = 5000;
SELECT @Resultado;
"@
        if ($consulta.ExecuteScalar() -lt 0) {
            throw 'Otra preparación está en curso. Intenta de nuevo cuando termine.'
        }
    }
    catch [System.Data.SqlClient.SqlException] {
        throw 'No se pudo abrir o bloquear la base aislada. Revisa el acceso a SQL Server.'
    }

    if ($nueva) {
        Invoke-ScriptsSql $conexion $archivos
        $aplicadas = $versiones
    }
    else {
        $consulta.CommandText = "SELECT CASE WHEN OBJECT_ID(N'dbo.VersionBase', N'U') IS NULL THEN 0 ELSE 1 END"
        if ($consulta.ExecuteScalar() -ne 1) {
            throw 'La base existente no tiene el registro de preparación. Usa otro nombre para una base nueva.'
        }

        $consulta.CommandText = 'SELECT Script FROM dbo.VersionBase'
        $lector = $consulta.ExecuteReader()
        try {
            $aplicadas = @(while ($lector.Read()) { $lector.GetString(0) })
        }
        finally {
            $lector.Dispose()
        }
    }

    $aplicadasMigraciones = $aplicadas.Count - $versiones.Count
    if ($aplicadasMigraciones -lt 0 -or $aplicadasMigraciones -gt $migraciones.Count) {
        throw 'El historial SQL de la base es desconocido. Se detuvo la preparación.'
    }

    $orden = $versiones + $versionesMigraciones
    $esperadas = @($orden | Select-Object -First $aplicadas.Count)
    if (Compare-Object $esperadas $aplicadas -CaseSensitive) {
        throw 'El historial SQL de la base es desconocido. Se detuvo la preparación.'
    }

    foreach ($migracion in ($migraciones | Select-Object -Skip $aplicadasMigraciones)) {
        Invoke-ScriptsSql $conexion @($migracion)
    }
    if (!$nueva -and $aplicadasMigraciones -eq $migraciones.Count) {
        Write-Host 'La base ya estaba preparada. Se conservaron los datos.'
    }
}
finally {
    $conexion.Dispose()
}

if ($CorreoAdministrador) {
    $clave = $env:RESENAS_ADMIN_PASSWORD
    if ([string]::IsNullOrEmpty($clave)) {
        $entrada = Read-Host 'Contraseña del administrador' -AsSecureString
        $credencial = [pscredential]::new('administrador', $entrada)
        $clave = $credencial.GetNetworkCredential().Password
    }
    if ($clave -match '[\r\n]') {
        throw 'La contraseña no puede contener saltos de línea.'
    }

    $proyecto = Join-Path $raiz 'src/ResenasContenidoDigitalWeb'
    $OutputEncoding = [Text.UTF8Encoding]::new($false)
    $claveExterna = $env:RESENAS_ADMIN_PASSWORD
    try {
        $env:RESENAS_ADMIN_PASSWORD = $null
        $clave | dotnet run --project $proyecto --no-launch-profile -- crear-administrador-demo $CorreoAdministrador
    }
    finally {
        $clave = $null
        $env:RESENAS_ADMIN_PASSWORD = $claveExterna
    }
    if ($LASTEXITCODE -ne 0) {
        throw 'No se creó el administrador solicitado.'
    }
}
