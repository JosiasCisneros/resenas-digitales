function Assert-Igual($esperado, $real, [string]$caso) {
    if ($esperado -cne $real) { throw "Falló $caso. Esperado: $esperado. Recibido: $real." }
}

function Nueva-Consulta($conexion, [string]$sql, [hashtable]$parametros = @{}, $transaccion = $null) {
    $comando = $conexion.CreateCommand()
    $comando.CommandText = $sql
    $comando.Transaction = $transaccion
    $comando.CommandTimeout = 15
    foreach ($par in $parametros.GetEnumerator()) {
        $null = $comando.Parameters.AddWithValue($par.Key, $par.Value)
    }
    return $comando
}

function Escalar([string]$sql, [hashtable]$parametros = @{}) {
    $comando = Nueva-Consulta $conexion $sql $parametros
    try { return $comando.ExecuteScalar() }
    finally { $comando.Dispose() }
}

function Ejecutar([string]$sql, [hashtable]$parametros = @{}) {
    $comando = Nueva-Consulta $conexion $sql $parametros
    try { $null = $comando.ExecuteNonQuery() }
    finally { $comando.Dispose() }
}

function Crear-Contenido([string]$titulo) {
    return Escalar @"
INSERT dbo.Contenido (Titulo, Descripcion, FechaLanzamiento, DuracionMinutos, IdTipoContenido, IdClasificacion)
SELECT @Titulo, 'Dato ficticio', '20240101', 60, MIN(t.IdTipoContenido), MIN(c.IdClasificacion)
FROM dbo.TipoContenido t CROSS JOIN dbo.ClasificacionEdad c;
SELECT CONVERT(int, SCOPE_IDENTITY());
"@ @{ '@Titulo' = $titulo }
}

function Preparar-Base01($configuracion, [string]$raiz) {
    $nombre = $configuracion.InitialCatalog
    if ($nombre -cnotmatch '\AResenasDigitales_Pruebas_[a-f0-9]{32}\z') {
        throw 'La base 01 para pruebas debe tener un nombre aislado generado por la prueba.'
    }
    $maestra = [System.Data.SqlClient.SqlConnectionStringBuilder]::new($configuracion.ConnectionString)
    $maestra['Initial Catalog'] = 'master'
    $con = [System.Data.SqlClient.SqlConnection]::new($maestra.ConnectionString)
    try {
        $con.Open()
        $comando = Nueva-Consulta $con "CREATE DATABASE [$nombre]"
        try { $null = $comando.ExecuteNonQuery() }
        finally { $comando.Dispose() }
    }
    finally { $con.Dispose() }

    $con = [System.Data.SqlClient.SqlConnection]::new($configuracion.ConnectionString)
    try {
        $con.Open()
        $tx = $con.BeginTransaction()
        try {
            foreach ($carpeta in 'schema', 'seeds') {
                foreach ($archivo in (Get-ChildItem "$raiz/database/$carpeta/*.sql" | Sort-Object Name)) {
                    $lotes = [IO.File]::ReadAllText($archivo.FullName) -split '(?im)^[ \t]*GO[ \t]*\r?$'
                    foreach ($lote in $lotes) {
                        if (![string]::IsNullOrWhiteSpace($lote)) {
                            $comando = Nueva-Consulta $con $lote @{} $tx
                            try { $null = $comando.ExecuteNonQuery() }
                            finally { $comando.Dispose() }
                        }
                    }
                    $comando = Nueva-Consulta $con 'INSERT dbo.VersionBase (Script) VALUES (@Script)' @{
                        '@Script' = "$carpeta/$($archivo.Name)"
                    } $tx
                    try { $null = $comando.ExecuteNonQuery() }
                    finally { $comando.Dispose() }
                }
            }
            $tx.Commit()
        }
        finally { $tx.Dispose() }
    }
    finally { $con.Dispose() }
}

function Assert-ErrorSql([int]$numero, [scriptblock]$ejecutar, [string]$caso) {
    try { & $ejecutar }
    catch {
        $errorSql = $_.Exception.GetBaseException()
        if ($errorSql -isnot [System.Data.SqlClient.SqlException]) { throw }
        Assert-Igual $numero $errorSql.Number $caso
        return
    }
    throw "Falló $caso. Se esperaba un error SQL."
}

function Probar-Carrera([string]$sqlPrimero, [hashtable]$paramsPrimero, [string]$sqlSegundo, [hashtable]$paramsSegundo, [int]$errorEsperado) {
    $primera = [System.Data.SqlClient.SqlConnection]::new($conexion.ConnectionString)
    $segunda = [System.Data.SqlClient.SqlConnection]::new($conexion.ConnectionString)
    try {
        $primera.Open()
        $segunda.Open()
        $comando = Nueva-Consulta $segunda 'SELECT @@SPID'
        try { $idSegunda = [int]$comando.ExecuteScalar() }
        finally { $comando.Dispose() }

        $tx1 = $primera.BeginTransaction()
        $tx2 = $segunda.BeginTransaction()
        try {
            $comando1 = Nueva-Consulta $primera $sqlPrimero $paramsPrimero $tx1
            try { $null = $comando1.ExecuteNonQuery() }
            finally { $comando1.Dispose() }

            $comando2 = Nueva-Consulta $segunda $sqlSegundo $paramsSegundo $tx2
            $espera = Nueva-Consulta $primera @"
SELECT COUNT(*) FROM sys.dm_exec_requests
WHERE session_id = @Otra AND blocking_session_id = @@SPID AND wait_type LIKE 'LCK[_]%';
"@ @{ '@Otra' = $idSegunda } $tx1
            try {
                $pendiente = $comando2.ExecuteNonQueryAsync()
                $reloj = [Diagnostics.Stopwatch]::StartNew()
                $bloqueada = $false
                while (!$pendiente.IsCompleted -and $reloj.Elapsed.TotalSeconds -lt 5) {
                    if ($espera.ExecuteScalar() -eq 1) {
                        $bloqueada = $true
                        break
                    }
                }
                Assert-Igual $true $bloqueada 'la segunda transacción espera un bloqueo real de la primera'
                $tx1.Commit()

                if ($errorEsperado) {
                    Assert-ErrorSql $errorEsperado { $null = $pendiente.GetAwaiter().GetResult() } 'resultado de la segunda transacción'
                }
                else {
                    $null = $pendiente.GetAwaiter().GetResult()
                    $tx2.Commit()
                }
            }
            finally {
                $espera.Dispose()
                $comando2.Dispose()
            }
        }
        finally {
            $tx1.Dispose()
            $tx2.Dispose()
        }
    }
    finally {
        $primera.Dispose()
        $segunda.Dispose()
    }
}
