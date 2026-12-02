#Requires -Version 7.4
param([switch]$Aplicar)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Configuracion-Local.ps1')
$config = Get-ConfiguracionLocal
$origen = [System.Data.SqlClient.SqlConnection]::new(
    'Data Source=lpc:.\SQLEXPRESS;Initial Catalog=BD_ResenasContenidoDigital;Integrated Security=True;ApplicationIntent=ReadOnly;Connect Timeout=5')
$destino = [System.Data.SqlClient.SqlConnection]::new($config.ConnectionString)
$raiz = Split-Path -Parent $PSScriptRoot
$transaccion = $null

function Get-Identidad($conexion) {
    $comando = $conexion.CreateCommand()
    try {
        $comando.CommandText = @"
SELECT CONVERT(nvarchar(128), SERVERPROPERTY('ServerName')) AS Servidor, DB_NAME() AS Base,
       CONVERT(nvarchar(128), DATABASEPROPERTYEX(DB_NAME(), 'Collation')) AS Intercalacion;
"@
        $lector = $comando.ExecuteReader()
        try {
            if (!$lector.Read()) { throw 'No se pudo verificar la identidad de SQL Server.' }
            return [pscustomobject]@{ Servidor = $lector.GetString(0); Base = $lector.GetString(1); Intercalacion = $lector.GetString(2) }
        }
        finally { $lector.Dispose() }
    }
    finally { $comando.Dispose() }
}

function New-PasswordHasher {
    $runtime = @(dotnet --list-runtimes | ForEach-Object {
        if ($_ -match '^Microsoft\.AspNetCore\.App (8\.0\.\d+) \[(.+)\]$') {
            [pscustomobject]@{ Version = [version]$Matches[1]; Ruta = Join-Path $Matches[2] $Matches[1] }
        }
    } | Sort-Object Version -Descending | Select-Object -First 1)
    if ($runtime.Count -ne 1) { throw 'Instala el runtime ASP.NET Core 8 que requiere la demo.' }

    foreach ($biblioteca in 'Microsoft.Extensions.Options', 'Microsoft.AspNetCore.Cryptography.Internal',
        'Microsoft.AspNetCore.Cryptography.KeyDerivation', 'Microsoft.Extensions.Identity.Core') {
        $null = [Reflection.Assembly]::LoadFrom((Join-Path $runtime[0].Ruta "$biblioteca.dll"))
    }
    return [Microsoft.AspNetCore.Identity.PasswordHasher[string]]::new()
}

try {
    try {
        $origen.Open()
        $academica = Get-Identidad $origen
    }
    catch {
        throw 'No se pudo leer la base académica en SQLEXPRESS. El respaldo se puede restaurar en otra base con autorización.'
    }

    $destino.Open()
    $demo = Get-Identidad $destino
    if ($academica.Base -ne 'BD_ResenasContenidoDigital' -or $demo.Base -ne $config.InitialCatalog -or
        $demo.Base -eq $academica.Base -or $academica.Servidor -ne $demo.Servidor -or
        $academica.Intercalacion -ne $demo.Intercalacion) {
        throw 'Origen y destino deben ser bases distintas de la misma instancia local y tener la misma intercalación.'
    }

    if ($Aplicar) {
        $red = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
        $dotnetDemo = Get-CimInstance Win32_Process -Filter "Name = 'dotnet.exe'" -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -match '(?i)ResenasContenidoDigitalWeb\.dll' }
        if ($red.GetActiveTcpListeners().Port -contains 5186 -or $dotnetDemo -or
            (Get-Process -Name 'ResenasContenidoDigitalWeb' -ErrorAction SilentlyContinue)) {
            throw 'Detén la aplicación de demo antes de ejecutar la importación. El importador no detiene procesos.'
        }
    }

    $transaccion = $destino.BeginTransaction([System.Data.IsolationLevel]::Serializable)
    $cmd = $destino.CreateCommand()
    try {
        $cmd.Transaction = $transaccion
        if ($Aplicar) {
            $cmd.CommandText = @"
DECLARE @Resultado int;
EXEC @Resultado = sys.sp_getapplock @Resource = N'ResenasDigitales.ImportacionAcademica',
    @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 5000;
SELECT @Resultado;
"@
            if ($cmd.ExecuteScalar() -lt 0) { throw 'Ya hay otra importación en curso.' }
        }

        $cmd.CommandText = @"
SELECT CASE WHEN OBJECT_ID(N'dbo.VersionBase', N'U') IS NULL THEN 0 ELSE 1 END;
"@
        if ($cmd.ExecuteScalar() -ne 1) { throw 'Prepara una base demo actual antes de importar.' }
        $cmd.CommandText = "SELECT COUNT(*) FROM dbo.VersionBase WHERE Script IN ('schema/01_tablas.sql','migrations/04_indices.sql');"
        if ($cmd.ExecuteScalar() -ne 2) { throw 'La demo no tiene el esquema actual preparado.' }

        $cmd.CommandText = @"
SELECT COUNT(*) FROM sys.extended_properties
WHERE class=0 AND name=N'ResenasDigitales.ImportacionAcademica';
"@
        if ($cmd.ExecuteScalar() -eq 1) {
            $transaccion.Commit()
            Write-Host 'La carga académica ya se completó. Se conservaron los datos.'
            return
        }

        $cmd.CommandText = [IO.File]::ReadAllText((Join-Path $raiz 'database/demo/02_diagnostico_academico.sql'))
        $lector = $cmd.ExecuteReader()
        $problemas = [Collections.Generic.List[string]]::new()
        try {
            while ($lector.Read()) {
                $revision = '{0}: {1}' -f $lector.GetString(1), $lector.GetInt32(2)
                if ($lector.GetInt32(0) -eq 1) {
                    if ($lector.GetInt32(2) -gt 0) { $problemas.Add($revision) }
                }
                else { Write-Host $revision }
            }
        }
        finally { $lector.Dispose() }
        if ($problemas.Count) { throw "La carga requiere revisión. $($problemas -join '; ')." }
        Write-Host 'Diagnóstico completo: sin incompatibilidades.'
        if (!$Aplicar) {
            $transaccion.Commit()
            return
        }

        $cmd.CommandText = @"
CREATE TABLE #AutoresAcademicos (
    IdOrigen int PRIMARY KEY, Numero int NOT NULL UNIQUE, Hash varchar(256) NOT NULL
);
"@
        $null = $cmd.ExecuteNonQuery()
        $cmd.CommandText = @"
SELECT IdUsuario FROM BD_ResenasContenidoDigital.dbo.Resena GROUP BY IdUsuario ORDER BY IdUsuario;
"@
        $lector = $cmd.ExecuteReader()
        try { $ids = @(while ($lector.Read()) { $lector.GetInt32(0) }) }
        finally { $lector.Dispose() }

        $hasher = New-PasswordHasher
        $cmd.CommandText = 'INSERT #AutoresAcademicos (IdOrigen, Numero, Hash) VALUES (@Id, @Numero, @Hash);'
        $id = $cmd.Parameters.Add('@Id', [System.Data.SqlDbType]::Int)
        $numero = $cmd.Parameters.Add('@Numero', [System.Data.SqlDbType]::Int)
        $hash = $cmd.Parameters.Add('@Hash', [System.Data.SqlDbType]::VarChar, 256)
        for ($i = 0; $i -lt $ids.Count; $i++) {
            $id.Value = $ids[$i]
            $numero.Value = $i + 1
            $secreto = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
            try {
                $hash.Value = $hasher.HashPassword('autor-academico', $secreto)
                $null = $cmd.ExecuteNonQuery()
            }
            finally { $secreto = $null }
        }
        $cmd.Parameters.Clear()

        $cmd.CommandText = [IO.File]::ReadAllText((Join-Path $raiz 'database/demo/03_importacion_academica.sql'))
        $lector = $cmd.ExecuteReader()
        try {
            if (!$lector.Read()) { throw 'La importación no devolvió cantidades.' }
            $resultado = 'Tipos nuevos: {0}. Clasificaciones nuevas: {1}. Géneros nuevos: {2}. Contenidos: {3}. Asociaciones: {4}. Reseñas: {5}. Autores: {6}.' -f
                $lector.GetInt32(0), $lector.GetInt32(1), $lector.GetInt32(2), $lector.GetInt32(3),
                $lector.GetInt32(4), $lector.GetInt32(5), $lector.GetInt32(6)
        }
        finally { $lector.Dispose() }
        $transaccion.Commit()
        Write-Host $resultado
    }
    finally { $cmd.Dispose() }
}
catch {
    $errorSql = $_.Exception.GetBaseException()
    if ($errorSql -is [System.Data.SqlClient.SqlException]) {
        throw "Falló SQL Server (código $($errorSql.Number)). La carga no se confirmó."
    }
    throw
}
finally {
    if ($transaccion) { $transaccion.Dispose() }
    $origen.Dispose()
    $destino.Dispose()
}
