$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $raiz 'scripts/Configuracion-Local.ps1')
. (Join-Path $PSScriptRoot '02-Resenas-Sql.ps1')
. (Join-Path $PSScriptRoot '02-Resenas-Http.ps1')
$config = Get-ConfiguracionLocal -Pruebas
$cadenaAnterior = $env:ConnectionStrings__DefaultConnection
$proyecto = Join-Path $raiz 'src/ResenasContenidoDigitalWeb'
$dll = Join-Path $proyecto 'bin/Debug/net8.0/ResenasContenidoDigitalWeb.dll'
$url = 'http://127.0.0.1:5187'
$clientes = [Collections.Generic.List[System.Net.Http.HttpClient]]::new()
$servidor = $null
$conexion = $null

function Crear-Lista($cliente, [hashtable]$formulario) {
    $respuesta = Enviar-Formulario $cliente '/Listas/Crear' $formulario '/Listas'
    Assert-Igual 302 $respuesta.Codigo 'crear lista'
    $destino = [regex]::Match($respuesta.Destino, '^/Listas/Detalle/(\d+)$')
    Assert-Igual $true $destino.Success 'destino a lista creada'
    return [int]$destino.Groups[1].Value
}

function Agregar-Contenido($cliente, [int]$lista, [int]$contenido) {
    return Enviar-Formulario $cliente "/Listas/Agregar/$lista" @{ idContenido=$contenido } "/Listas/Detalle/$lista"
}

try {
    Assert-Igual $true (Test-Path -LiteralPath $dll) 'compilar antes de probar'
    $red = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
    Assert-Igual $false ($red.GetActiveTcpListeners().Port -contains 5187) 'puerto de pruebas disponible'

    $nombre = "ResenasDigitales_Pruebas_$([Guid]::NewGuid().ToString('N'))"
    $config['Initial Catalog'] = $nombre
    $env:ConnectionStrings__DefaultConnection = $config.ConnectionString
    & (Join-Path $raiz 'scripts/Preparar-Demo.ps1') -Pruebas
    $conexion = [System.Data.SqlClient.SqlConnection]::new($config.ConnectionString)
    $conexion.Open()
    Assert-Igual 1 (Escalar "SELECT COUNT(*) FROM dbo.VersionBase WHERE Script='migrations/03_listas.sql'") 'instalación incluye listas'

    $correoAdmin = 'admin04@example.test'
    $correoAutor = 'autor04@example.test'
    $correoOtro = 'otro04@example.test'
    $clave = [Guid]::NewGuid().ToString('N')
    $clave | dotnet $dll crear-administrador-demo $correoAdmin
    Assert-Igual 0 $LASTEXITCODE 'administrador de prueba'
    Ejecutar @"
INSERT dbo.Usuario (NombreUsuario, CorreoElectronico, ContrasenaHash, IdRol)
SELECT cuentas.Nombre, cuentas.Correo, u.ContrasenaHash, r.IdRol
FROM dbo.Usuario u CROSS JOIN dbo.Rol r
CROSS JOIN (VALUES (N'Autor ficticio', @Autor), (N'Otra cuenta ficticia', @Otro)) cuentas(Nombre, Correo)
WHERE u.CorreoElectronico=@Admin AND r.NombreRol='Usuario';
"@ @{ '@Autor'=$correoAutor; '@Otro'=$correoOtro; '@Admin'=$correoAdmin }
    $usuarioPorCorreo = 'SELECT IdUsuario FROM dbo.Usuario WHERE CorreoElectronico=@Correo'
    $idAutor = Escalar $usuarioPorCorreo @{ '@Correo'=$correoAutor }
    $idOtro = Escalar $usuarioPorCorreo @{ '@Correo'=$correoOtro }
    $idAdmin = Escalar $usuarioPorCorreo @{ '@Correo'=$correoAdmin }

    $servidor = Start-Process -FilePath (Get-Command dotnet).Source -ArgumentList @(
        ('"{0}"' -f $dll), '--environment', 'Development', '--urls', $url
    ) -WorkingDirectory $proyecto -WindowStyle Hidden -PassThru
    $anonimo = Nueva-Sesion
    $autor = Nueva-Sesion
    $otro = Nueva-Sesion
    $admin = Nueva-Sesion
    $listo = $false
    for ($intento = 0; $intento -lt 25 -and !$servidor.HasExited; $intento++) {
        try { $listo = (Solicitar $anonimo '/Listas').Codigo -eq 302 }
        catch { Start-Sleep -Milliseconds 250 }
        if ($listo) { break }
    }
    Assert-Igual $true $listo 'arranque y exigencia de sesión para listas'
    Assert-Igual 302 (Enviar-Formulario $autor '/Usuarios/Login' @{ CorreoElectronico=$correoAutor; Contrasena=$clave }).Codigo 'sesión de fixture autor'
    Assert-Igual 302 (Enviar-Formulario $otro '/Usuarios/Login' @{ CorreoElectronico=$correoOtro; Contrasena=$clave }).Codigo 'sesión de fixture de otra cuenta'
    Assert-Igual 302 (Enviar-Formulario $admin '/Usuarios/Login' @{ CorreoElectronico=$correoAdmin; Contrasena=$clave }).Codigo 'sesión de fixture administrador'

    foreach ($invalido in '   ', ('x' * 101)) {
        Assert-Igual 200 (Enviar-Formulario $autor '/Listas/Crear' @{ Nombre=$invalido } '/Listas').Codigo 'nombre inválido vuelve al formulario'
    }
    Assert-Igual 0 (Escalar 'SELECT COUNT(*) FROM dbo.ListaPersonal') 'nombres inválidos no crean filas'
    $lista = Crear-Lista $autor @{ Nombre="   Favoritos de O'Neil   "; IdUsuario=$idOtro }
    $descarte = Crear-Lista $autor @{ Nombre='Lista propia adicional' }
    $listaOtro = Crear-Lista $otro @{ Nombre='Lista privada de otra cuenta' }
    $listaAdmin = Crear-Lista $admin @{ Nombre='Lista privada del administrador' }
    $ruta = "/Listas/Detalle/$lista"
    Assert-Igual $idAutor (Escalar 'SELECT IdUsuario FROM dbo.ListaPersonal WHERE IdLista=@L' @{ '@L'=$lista }) 'propietario siempre de sesión'
    Assert-Igual $idAdmin (Escalar 'SELECT IdUsuario FROM dbo.ListaPersonal WHERE IdLista=@L' @{ '@L'=$listaAdmin }) 'administrador puede crear una lista propia'
    Assert-Igual "Favoritos de O'Neil" (Escalar 'SELECT NombreLista FROM dbo.ListaPersonal WHERE IdLista=@L' @{ '@L'=$lista }) 'nombre inicial recortado'
    $nombrePrivado = 'Colección privada del autor'
    Assert-Igual 302 (Enviar-Formulario $autor "/Listas/Renombrar/$lista" @{ Nombre="  $nombrePrivado  "; id=$listaOtro } $ruta).Codigo 'renombrar por identificador de ruta'
    Assert-Igual $nombrePrivado (Escalar 'SELECT NombreLista FROM dbo.ListaPersonal WHERE IdLista=@L' @{ '@L'=$lista }) 'renombrar persiste nombre recortado'
    Assert-Igual $true (Solicitar $autor '/Listas').Html.Contains($nombrePrivado) 'propietario lista su contenido'
    Assert-Igual $true (Solicitar $autor $ruta).Html.Contains($nombrePrivado) 'propietario consulta detalle'

    $contenido = Crear-Contenido 'Contenido privado de la prueba'
    $carrera = Crear-Contenido 'Contenido de la carrera de listas'
    $inactivo = Crear-Contenido 'Contenido inactivo fuera de la lista'
    $idDetalleSql = 'SELECT IdListaDetalle FROM dbo.ListaDetalle WHERE IdLista=@L AND IdContenido=@C'
    $filasPar = 'SELECT COUNT(*) FROM dbo.ListaDetalle WHERE IdLista=@L AND IdContenido=@C'
    $par = @{ '@L'=$lista; '@C'=$contenido }
    Assert-Igual 302 (Agregar-Contenido $autor $lista $contenido).Codigo 'propietario agrega contenido activo'
    Assert-Igual 302 (Agregar-Contenido $otro $listaOtro $contenido).Codigo 'mismo contenido admitido en otra lista'
    $detalle = Escalar $idDetalleSql $par
    $detalleOtro = Escalar $idDetalleSql @{ '@L'=$listaOtro; '@C'=$contenido }
    Assert-Igual $true ($detalle -is [int]) 'relación persistida'
    Assert-Igual $true (Solicitar $autor $ruta).Html.Contains("href=""/Catalogo/Detalle/$contenido""") 'entrada activa enlaza a catálogo'

    foreach ($cliente in $otro,$admin) {
        Assert-Igual $false (Solicitar $cliente '/Listas').Html.Contains($nombrePrivado) 'índice de otra cuenta omite la lista'
        Assert-Igual 404 (Solicitar $cliente $ruta).Codigo 'lectura ajena devuelve 404'
        Assert-Igual 404 (Enviar-Formulario $cliente "/Listas/Renombrar/$lista" @{ Nombre='Cambio ajeno' } '/Listas').Codigo 'renombrar ajena devuelve 404'
        Assert-Igual 404 (Enviar-Formulario $cliente "/Listas/Agregar/$lista" @{ idContenido=$carrera } '/Listas').Codigo 'agregar a ajena devuelve 404'
        Assert-Igual 404 (Enviar-Formulario $cliente "/Listas/Quitar/$lista" @{ idDetalle=$detalle } '/Listas').Codigo 'quitar de ajena devuelve 404'
        Assert-Igual 404 (Enviar-Formulario $cliente "/Listas/Eliminar/$lista" @{} '/Listas').Codigo 'eliminar ajena devuelve 404'
    }
    Assert-Igual 404 (Solicitar $autor '/Listas/Detalle/999999').Codigo 'recurso inexistente usa misma respuesta'
    Assert-Igual 404 (Enviar-Formulario $autor "/Listas/Quitar/$lista" @{ idDetalle=$detalleOtro } $ruta).Codigo 'detalle de otro propietario no coincide con lista propia'
    Assert-Igual 404 (Enviar-Formulario $autor "/Listas/Quitar/$descarte" @{ idDetalle=$detalle } "/Listas/Detalle/$descarte").Codigo 'detalle de otra lista propia también se rechaza'
    Assert-Igual 1 (Escalar $filasPar $par) 'manipulaciones conservan detalle del autor'
    Assert-Igual 1 (Escalar $filasPar @{ '@L'=$listaOtro; '@C'=$contenido }) 'manipulación conserva detalle de la otra cuenta'
    Assert-Igual 0 (Escalar $filasPar @{ '@L'=$lista; '@C'=$carrera }) 'intentos ajenos no agregaron contenido'
    Assert-Igual $nombrePrivado (Escalar 'SELECT NombreLista FROM dbo.ListaPersonal WHERE IdLista=@L' @{ '@L'=$lista }) 'intentos ajenos no renombraron ni eliminaron'
    $reporte = Solicitar $admin '/Reportes'
    Assert-Igual 200 $reporte.Codigo 'reportes administrativos disponibles'
    Assert-Igual $false ($reporte.Html.Contains($nombrePrivado) -or $reporte.Html.Contains('Lista privada de otra cuenta')) 'reportes omiten listas ajenas'
    Assert-Igual 1 (Escalar "SELECT CASE WHEN OBJECT_ID('dbo.VW_ContenidosEnListasPersonales', 'V') IS NULL THEN 1 ELSE 0 END") 'sin vista heredada de listas ajenas'
    Write-Host 'PASS flujo privado, denegación a Usuario y Administrador, detalles intercambiados y reportes.'

    $duplicado = Agregar-Contenido $autor $lista $contenido
    Assert-Igual 302 $duplicado.Codigo 'duplicado devuelve al detalle'
    $mensaje = Solicitar $autor $duplicado.Destino
    Assert-Igual $true $mensaje.Html.Contains('Este contenido ya está en la lista.') 'duplicado tiene mensaje comprensible'
    Assert-Igual $false ($mensaje.Html -match 'SqlException|UNIQUE KEY|51102') 'duplicado omite errores técnicos'
    Assert-ErrorSql 2627 { Ejecutar 'INSERT dbo.ListaDetalle (IdLista, IdContenido) VALUES (@L, @C)' $par } 'restricción única SQL sigue activa'

    $alta = 'EXEC dbo.sp_InsertContenidoALista @L, @C, @U;'
    $paramsCarrera = @{ '@L'=$lista; '@C'=$carrera; '@U'=$idAutor }
    Probar-Carrera $alta $paramsCarrera $alta $paramsCarrera 51102
    Assert-Igual 1 (Escalar $filasPar @{ '@L'=$lista; '@C'=$carrera }) 'dos conexiones conservan una sola relación'
    Write-Host 'PASS duplicado comprensible y una sola relación tras dos altas concurrentes.'

    Ejecutar 'UPDATE dbo.ListaPersonal SET EstadoActiva=0 WHERE IdLista=@L' @{ '@L'=$descarte }
    $resultado = Agregar-Contenido $autor $descarte $carrera
    Assert-Igual $true (Solicitar $autor $resultado.Destino).Html.Contains('Esta lista está inactiva.') 'lista inactiva no admite alta'
    Ejecutar 'UPDATE dbo.Contenido SET EstadoActivo=0 WHERE IdContenido IN (@C, @Inactivo)' @{ '@C'=$contenido; '@Inactivo'=$inactivo }
    $resultado = Agregar-Contenido $autor $lista $inactivo
    Assert-Igual $true (Solicitar $autor $resultado.Destino).Html.Contains('El contenido no está disponible.') 'contenido inactivo no admite alta'
    Assert-Igual 0 (Escalar $filasPar @{ '@L'=$lista; '@C'=$inactivo }) 'contenido inactivo no se agregó'
    $entradaNoDisponible = Solicitar $autor $ruta
    Assert-Igual $true $entradaNoDisponible.Html.Contains('Contenido privado de la prueba (no disponible)') 'entrada guardada se muestra como no disponible'
    Assert-Igual $false $entradaNoDisponible.Html.Contains("href=""/Catalogo/Detalle/$contenido""") 'entrada inactiva no enlaza a ficha pública'
    Assert-Igual 1 (Escalar $filasPar $par) 'inactivar conserva relación histórica'
    Assert-Igual 302 (Enviar-Formulario $autor "/Listas/Quitar/$lista" @{ idDetalle=$detalle } $ruta).Codigo 'propietario quita contenido inactivo'
    Assert-Igual 0 (Escalar $filasPar $par) 'quitar afecta solo el detalle solicitado'

    Ejecutar "EXEC dbo.sp_InsertResena @U, @C, 7, N'Reseña que debe sobrevivir';" @{ '@U'=$idAutor; '@C'=$carrera }
    Assert-Igual 400 (Solicitar $autor "/Listas/Eliminar/$lista" @{}).Codigo 'eliminación exige antifalsificación'
    Assert-Igual 405 (Solicitar $autor "/Listas/Eliminar/$lista").Codigo 'eliminación solo por POST'
    Assert-Igual 302 (Enviar-Formulario $autor "/Listas/Eliminar/$lista" @{} $ruta).Codigo 'propietario elimina su lista'
    Assert-Igual 404 (Solicitar $autor $ruta).Codigo 'lista eliminada no se consulta'
    Assert-Igual 0 (Escalar 'SELECT COUNT(*) FROM dbo.ListaDetalle WHERE IdLista=@L' @{ '@L'=$lista }) 'eliminar limpia todos los detalles de la lista'
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Contenido WHERE IdContenido=@C' @{ '@C'=$carrera }) 'eliminar lista conserva contenido'
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Resena WHERE IdContenido=@C AND IdUsuario=@U' @{ '@C'=$carrera; '@U'=$idAutor }) 'eliminar lista conserva reseñas'
    Assert-Igual 1 (Escalar $filasPar @{ '@L'=$listaOtro; '@C'=$contenido }) 'eliminar lista conserva lista ajena'
    Write-Host 'PASS inactivos conservados y removibles, eliminación protegida y reseñas intactas.'
    Write-Host "Comprobaciones de 04 completadas. Base aislada conservada: $nombre."
}
finally {
    foreach ($clienteHttp in $clientes) { $clienteHttp.Dispose() }
    if ($servidor -and !$servidor.HasExited) { Stop-Process -InputObject $servidor }
    if ($conexion) { $conexion.Dispose() }
    $env:ConnectionStrings__DefaultConnection = $cadenaAnterior
}
