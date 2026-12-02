$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $raiz 'scripts/Configuracion-Local.ps1')
. (Join-Path $PSScriptRoot '02-Resenas-Sql.ps1')
. (Join-Path $PSScriptRoot '02-Resenas-Http.ps1')
. (Join-Path $PSScriptRoot '02-Resenas-Transacciones.ps1')
$config = Get-ConfiguracionLocal -Pruebas
$cadenaAnterior = $env:ConnectionStrings__DefaultConnection
$preparar = Join-Path $raiz 'scripts/Preparar-Demo.ps1'
$proyecto = Join-Path $raiz 'src/ResenasContenidoDigitalWeb'
$dll = Join-Path $proyecto 'bin/Debug/net8.0/ResenasContenidoDigitalWeb.dll'
$url = 'http://127.0.0.1:5187'
$clientes = [Collections.Generic.List[System.Net.Http.HttpClient]]::new()
$servidor = $null
$conexion = $null

$insertar = 'EXEC dbo.sp_InsertResena @Autor, @Contenido, @Puntos, @Texto;'
$editar = 'EXEC dbo.sp_EditarResena @Autor, @Resena, @Puntos, @Texto;'
$promedio = 'SELECT PromedioCalificacion FROM dbo.Contenido WHERE IdContenido=@Contenido'
$filas = 'SELECT COUNT(*) FROM dbo.Resena WHERE IdContenido=@Contenido'
$datosResenas = 'SELECT IdResena, IdUsuario, IdContenido, Calificacion, Comentario, FechaResena, EstadoVisible FROM dbo.Resena ORDER BY IdResena FOR JSON PATH'
$datosBitacora = 'SELECT COUNT(*) FROM dbo.BitacoraResena'
$buscarResena = 'SELECT IdResena FROM dbo.Resena WHERE IdUsuario=@Autor AND IdContenido=@Contenido'

try {
    Assert-Igual $true (Test-Path -LiteralPath $dll) 'compilar antes de probar'
    $red = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
    Assert-Igual $false ($red.GetActiveTcpListeners().Port -contains 5187) 'puerto de pruebas disponible'

    $nombreNueva = "ResenasDigitales_Pruebas_$([Guid]::NewGuid().ToString('N'))"
    $config['Initial Catalog'] = $nombreNueva
    $env:ConnectionStrings__DefaultConnection = $config.ConnectionString
    & $preparar -Pruebas
    $conexion = [System.Data.SqlClient.SqlConnection]::new($config.ConnectionString)
    $conexion.Open()
    Assert-Igual 1 (Escalar "SELECT COUNT(*) FROM dbo.VersionBase WHERE Script='migrations/01_resenas.sql'") 'preparación nueva incluye 02'
    $versionInicial = Escalar "SELECT FechaAplicacion FROM dbo.VersionBase WHERE Script='migrations/01_resenas.sql'"
    & $preparar -Pruebas
    Assert-Igual $versionInicial (Escalar "SELECT FechaAplicacion FROM dbo.VersionBase WHERE Script='migrations/01_resenas.sql'") 'preparación nueva repetida conserva versión'
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Contenido') 'preparación nueva repetida no resembra contenido'
    $conexion.Dispose()
    $conexion = $null

    $nombre01 = "ResenasDigitales_Pruebas_$([Guid]::NewGuid().ToString('N'))"
    $config['Initial Catalog'] = $nombre01
    $env:ConnectionStrings__DefaultConnection = $config.ConnectionString
    Preparar-Base01 $config $raiz
    $conexion = [System.Data.SqlClient.SqlConnection]::new($config.ConnectionString)
    $conexion.Open()

    $correoAutor = 'autor02@example.test'
    $correoOtro = 'otro02@example.test'
    $clave = [Guid]::NewGuid().ToString('N')
    $clave | dotnet $dll crear-administrador-demo $correoOtro
    Assert-Igual 0 $LASTEXITCODE 'creación del fixture de cuenta'
    Ejecutar @"
INSERT dbo.Usuario (NombreUsuario, CorreoElectronico, ContrasenaHash, IdRol)
SELECT N'Autor ficticio', @Autor, u.ContrasenaHash, r.IdRol
FROM dbo.Usuario u CROSS JOIN dbo.Rol r
WHERE u.CorreoElectronico=@Otro AND r.NombreRol='Usuario';
"@ @{ '@Autor' = $correoAutor; '@Otro' = $correoOtro }
    $idUsuario = 'SELECT IdUsuario FROM dbo.Usuario WHERE CorreoElectronico=@Correo'
    $autor = Escalar $idUsuario @{ '@Correo' = $correoAutor }
    $otro = Escalar $idUsuario @{ '@Correo' = $correoOtro }
    $idBase01 = Escalar 'SELECT MIN(IdContenido) FROM dbo.Contenido'
    $idSinVotos = Crear-Contenido 'Contenido 01 sin votos'

    Ejecutar @"
INSERT dbo.Resena (IdUsuario, IdContenido, Calificacion, Comentario, EstadoVisible)
VALUES (@Autor, @Contenido, 7, 'Visible 01', 1), (@Otro, @Contenido, 10, 'Oculta 01', 0);
UPDATE dbo.Contenido SET PromedioCalificacion=10 WHERE IdContenido IN (@Contenido, @SinVotos);
"@ @{ '@Autor' = $autor; '@Otro' = $otro; '@Contenido' = $idBase01; '@SinVotos' = $idSinVotos }
    $snapshot = Escalar $datosResenas
    $idOculta = Escalar $buscarResena @{ '@Autor' = $otro; '@Contenido' = $idBase01 }

    $idDuplicada = Escalar @"
INSERT dbo.Resena (IdUsuario, IdContenido, Calificacion, Comentario)
VALUES (@Autor, @Contenido, 6, 'Duplicado ficticio fixture');
SELECT CONVERT(int, SCOPE_IDENTITY());
"@ @{ '@Autor' = $autor; '@Contenido' = $idBase01 }
    $bloqueada = $false
    try { & $preparar -Pruebas }
    catch {
        if ($_.Exception.Message -notlike '*reseñas duplicadas*') { throw }
        $bloqueada = $true
    }
    Assert-Igual $true $bloqueada 'la migración identifica duplicados'
    Assert-Igual 3 (Escalar $filas @{ '@Contenido' = $idBase01 }) 'migración fallida conserva todas las reseñas'
    Assert-Igual 4 (Escalar 'SELECT COUNT(*) FROM dbo.VersionBase') 'migración fallida conserva el historial de 01'
    Ejecutar 'DELETE dbo.Resena WHERE IdResena=@Resena' @{ '@Resena' = $idDuplicada }

    Ejecutar 'INSERT dbo.VersionBase (Script) VALUES (''fixture/desconocido.sql'')'
    $bloqueada = $false
    try { & $preparar -Pruebas }
    catch {
        if ($_.Exception.Message -notlike '*historial SQL*desconocido*') { throw }
        $bloqueada = $true
    }
    Assert-Igual $true $bloqueada 'la preparación rechaza un historial desconocido'
    Ejecutar 'DELETE dbo.VersionBase WHERE Script=''fixture/desconocido.sql'''

    & $preparar -Pruebas
    Assert-Igual $snapshot (Escalar $datosResenas) 'migración preserva los datos y la identidad de cada reseña'
    Assert-Igual 2 (Escalar 'SELECT COUNT(*) FROM dbo.Usuario') 'migración conserva cuentas'
    Assert-Igual 2 (Escalar 'SELECT COUNT(*) FROM dbo.Contenido') 'migración conserva contenidos'
    Assert-Igual ([decimal]7) (Escalar $promedio @{ '@Contenido' = $idBase01 }) 'reconciliación solo cuenta reseñas visibles'
    Assert-Igual ([decimal]0) (Escalar $promedio @{ '@Contenido' = $idSinVotos }) 'reconciliación deja cero si no hay votos'
    $versionMigrada = Escalar "SELECT FechaAplicacion FROM dbo.VersionBase WHERE Script='migrations/01_resenas.sql'"
    $auditMigrada = Escalar $datosBitacora
    & $preparar -Pruebas
    Assert-Igual $snapshot (Escalar $datosResenas) 'repetir tras migrar conserva filas'
    Assert-Igual $auditMigrada (Escalar $datosBitacora) 'repetir tras migrar conserva bitácora'
    Assert-Igual $versionMigrada (Escalar "SELECT FechaAplicacion FROM dbo.VersionBase WHERE Script='migrations/01_resenas.sql'") 'repetir tras migrar conserva la fecha de aplicación'
    Write-Host 'PASS instalación nueva, actualización 01, bloqueo por duplicados y repetición sin reaplicar.'

    $servidor = Start-Process -FilePath (Get-Command dotnet).Source -ArgumentList @(
        ('"{0}"' -f $dll), '--environment', 'Development', '--urls', $url
    ) -WorkingDirectory $proyecto -WindowStyle Hidden -PassThru
    $cliente = Nueva-Sesion
    $otroCliente = Nueva-Sesion
    $listo = $false
    for ($intento = 0; $intento -lt 20 -and !$servidor.HasExited; $intento++) {
        try { $listo = (Solicitar $cliente '/Usuarios/Login').Codigo -eq 200 }
        catch { Start-Sleep -Milliseconds 250 }
        if ($listo) { break }
    }
    Assert-Igual $true $listo 'arranque de la aplicación de pruebas'
    Assert-Igual 302 (Enviar-Formulario $cliente '/Usuarios/Login' @{ CorreoElectronico=$correoAutor; Contrasena=$clave }).Codigo 'sesión de fixture del autor'
    Assert-Igual 302 (Enviar-Formulario $otroCliente '/Usuarios/Login' @{ CorreoElectronico=$correoOtro; Contrasena=$clave }).Codigo 'sesión de fixture de la otra cuenta'

    Assert-Igual $true (Solicitar $otroCliente '/Resenas').Html.Contains('Oculta 01') 'el autor puede consultar su reseña oculta'
    Assert-Igual 302 (Enviar-Formulario $otroCliente "/Resenas/Edit/$idOculta" @{
        Calificacion = 4; Comentario = 'Oculta editada'; EstadoVisible = 'true'
    }).Codigo 'el autor puede editar su reseña oculta'
    Assert-Igual 1 (Escalar "SELECT COUNT(*) FROM dbo.Resena WHERE IdResena=@Resena AND EstadoVisible=0 AND Calificacion=4 AND Comentario=N'Oculta editada'" @{
        '@Resena' = $idOculta
    }) 'editar no vuelve visible la reseña oculta'
    Assert-Igual ([decimal]7) (Escalar $promedio @{ '@Contenido' = $idBase01 }) 'editar oculta no altera el promedio'
    Assert-ErrorSql 51010 { Ejecutar $insertar @{ '@Autor' = $otro; '@Contenido' = $idBase01; '@Puntos' = 5; '@Texto' = 'Duplicado oculto' } } 'oculta ocupa su par de unicidad'
    Assert-ErrorSql 2627 {
        Ejecutar "INSERT dbo.Resena (IdUsuario, IdContenido, Calificacion, Comentario) VALUES (@Autor, @Contenido, 5, N'Duplicado');" @{
            '@Autor' = $otro; '@Contenido' = $idBase01
        }
    } 'unicidad aplicada por SQL incluso sin procedimiento'
    Assert-ErrorSql 547 { Ejecutar 'UPDATE dbo.Resena SET Calificacion=0 WHERE IdResena=@Resena' @{ '@Resena' = $idOculta } } 'CHECK SQL rechaza cero'
    Probar-FlujoResenas $cliente $otroCliente $autor $otro
    Probar-Transacciones $autor $otro

    Write-Host "Comprobaciones completadas. Bases aisladas conservadas: $nombreNueva y $nombre01."
}
finally {
    foreach ($clienteHttp in $clientes) { $clienteHttp.Dispose() }
    if ($servidor -and !$servidor.HasExited) { Stop-Process -InputObject $servidor }
    if ($conexion) { $conexion.Dispose() }
    $env:ConnectionStrings__DefaultConnection = $cadenaAnterior
}
