$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $raiz 'scripts/Configuracion-Local.ps1')
. (Join-Path $PSScriptRoot '02-Resenas-Sql.ps1')
. (Join-Path $PSScriptRoot '02-Resenas-Http.ps1')
. (Join-Path $PSScriptRoot '03-Catalogo-Visibilidad.ps1')
$config = Get-ConfiguracionLocal -Pruebas
$cadenaAnterior = $env:ConnectionStrings__DefaultConnection
$proyecto = Join-Path $raiz 'src/ResenasContenidoDigitalWeb'
$dll = Join-Path $proyecto 'bin/Debug/net8.0/ResenasContenidoDigitalWeb.dll'
$url = 'http://127.0.0.1:5187'
$clientes = [Collections.Generic.List[System.Net.Http.HttpClient]]::new()
$servidor = $null
$conexion = $null

function Probar-Catalogo([int]$tipo, [int]$genero, [int]$otroGenero, [int]$clasificacion) {
    $otroTipo = Escalar 'SELECT MAX(IdTipoContenido) FROM dbo.TipoContenido'
    Ejecutar @"
DECLARE @N int = 1, @Nombre varchar(150), @Id int;
WHILE @N <= 14
BEGIN
    SET @Nombre = 'Filtro O''Neil - ' + CASE
        WHEN @N BETWEEN 10 AND 11 THEN '10 Empate'
        ELSE RIGHT(CONCAT('0', @N), 2) END;
    INSERT dbo.Contenido (Titulo, Descripcion, FechaLanzamiento, DuracionMinutos, IdTipoContenido, IdClasificacion)
    VALUES (@Nombre, 'Fixture para catálogo', '20240101', NULL, CASE WHEN @N=13 THEN @OtroTipo ELSE @Tipo END, @Clase);
    SET @Id = CONVERT(int, SCOPE_IDENTITY());
    INSERT dbo.ContenidoGenero (IdContenido, IdGenero)
    VALUES (@Id, CASE WHEN @N=14 THEN @OtroGenero ELSE @Genero END);
    SET @N += 1;
END;
"@ @{ '@Tipo'=$tipo; '@OtroTipo'=$otroTipo; '@Clase'=$clasificacion; '@Genero'=$genero; '@OtroGenero'=$otroGenero }

    $titulo = [Uri]::EscapeDataString("Filtro O'Neil")
    $filtro = "/Catalogo?titulo=$titulo&tipo=$tipo&genero=$genero"
    $pag1 = Solicitar $anonimo "$filtro&pagina=1"
    $pag2 = Solicitar $anonimo "$filtro&pagina=2"
    Assert-Igual 200 $pag1.Codigo 'primera página con apóstrofo'
    Assert-Igual 200 $pag2.Codigo 'segunda página con apóstrofo'
    $patron = 'href="/Catalogo/Detalle/(\d+)"'
    $ids1 = @([regex]::Matches($pag1.Html, $patron) | ForEach-Object { [int]$_.Groups[1].Value })
    $ids2 = @([regex]::Matches($pag2.Html, $patron) | ForEach-Object { [int]$_.Groups[1].Value })
    Assert-Igual 10 $ids1.Count 'tamaño de primera página'
    Assert-Igual 2 $ids2.Count 'filtros combinados excluyen tipo y género distintos'
    Assert-Igual $true ($pag1.Html.Contains('10 Empate') -and $pag2.Html.Contains('10 Empate')) 'desempate atraviesa el límite de página'
    $empate = Escalar "SELECT MIN(IdContenido) FROM dbo.Contenido WHERE Titulo='Filtro O''Neil - 10 Empate'"
    Assert-Igual $empate $ids1[9] 'el menor ID queda primero en empate'
    Assert-Igual ($empate + 1) $ids2[0] 'el segundo ID queda en la página siguiente'
    Assert-Igual 12 @($ids1 + $ids2 | Sort-Object -Unique).Count 'páginas sin repeticiones'
    Assert-Igual $true ($pag1.Html.Contains('Siguiente') -and !$pag2.Html.Contains('Siguiente')) 'navegación de páginas'
    Assert-Igual $true ($pag1.Html -match 'href="[^"]*pagina=2[^"]*titulo=[^"]*tipo=[^"]*genero=') 'el enlace conserva los filtros'
    Assert-Igual $true (Solicitar $anonimo "/Catalogo?titulo=$titulo&tipo=$otroTipo").Html.Contains("Filtro O'Neil - 13") 'filtro de tipo'
    Assert-Igual $true (Solicitar $anonimo "/Catalogo?titulo=$titulo&genero=$otroGenero").Html.Contains("Filtro O'Neil - 14") 'filtro de género'
    Assert-Igual $true (Solicitar $anonimo '/Catalogo?titulo=%25').Html.Contains('No se encontraron contenidos.') 'búsqueda trata comodines como texto'
    Assert-Igual 400 (Solicitar $anonimo '/Catalogo?pagina=0').Codigo 'rechaza página por debajo del límite'
    Assert-Igual 400 (Solicitar $anonimo '/Catalogo?pagina=10001').Codigo 'rechaza página por encima del límite'
    Assert-Igual 400 (Solicitar $anonimo '/Catalogo?tipo=999999').Codigo 'rechaza tipo inexistente'
    Assert-Igual 400 (Solicitar $anonimo '/Catalogo?genero=999999').Codigo 'rechaza género inexistente'
    Write-Host 'PASS búsqueda literal, filtros y dos páginas con desempate.'
}

try {
    Assert-Igual $true (Test-Path -LiteralPath $dll) 'compilar antes de probar'
    $red = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
    Assert-Igual $false ($red.GetActiveTcpListeners().Port -contains 5187) 'puerto disponible para pruebas'

    $nombre = "ResenasDigitales_Pruebas_$([Guid]::NewGuid().ToString('N'))"
    $config['Initial Catalog'] = $nombre
    $env:ConnectionStrings__DefaultConnection = $config.ConnectionString
    & (Join-Path $raiz 'scripts/Preparar-Demo.ps1') -Pruebas
    $conexion = [System.Data.SqlClient.SqlConnection]::new($config.ConnectionString)
    $conexion.Open()
    Assert-Igual 1 (Escalar "SELECT COUNT(*) FROM dbo.VersionBase WHERE Script='migrations/02_catalogo.sql'") 'instalación nueva aplica 03'

    $correoAdmin = 'admin03@example.test'
    $correoAutor = 'autor03@example.test'
    $correoVisitante = 'visitante03@example.test'
    $clave = [Guid]::NewGuid().ToString('N')
    $clave | dotnet $dll crear-administrador-demo $correoAdmin
    Assert-Igual 0 $LASTEXITCODE 'administrador de prueba'
    Ejecutar @"
INSERT dbo.Usuario (NombreUsuario, CorreoElectronico, ContrasenaHash, IdRol)
SELECT cuentas.Nombre, cuentas.Correo, u.ContrasenaHash, r.IdRol
FROM dbo.Usuario u CROSS JOIN dbo.Rol r
CROSS JOIN (VALUES (N'Autor ficticio', @Autor), (N'Visitante ficticio', @Visitante)) cuentas(Nombre, Correo)
WHERE u.CorreoElectronico=@Admin AND r.NombreRol='Usuario';
"@ @{ '@Autor'=$correoAutor; '@Visitante'=$correoVisitante; '@Admin'=$correoAdmin }

    $servidor = Start-Process -FilePath (Get-Command dotnet).Source -ArgumentList @(
        ('"{0}"' -f $dll), '--environment', 'Development', '--urls', $url
    ) -WorkingDirectory $proyecto -WindowStyle Hidden -PassThru
    $anonimo = Nueva-Sesion
    $admin = Nueva-Sesion
    $autor = Nueva-Sesion
    $visitante = Nueva-Sesion
    $listo = $false
    for ($intento = 0; $intento -lt 25 -and !$servidor.HasExited; $intento++) {
        try { $listo = (Solicitar $anonimo '/Usuarios/Login').Codigo -eq 200 }
        catch { Start-Sleep -Milliseconds 250 }
        if ($listo) { break }
    }
    Assert-Igual $true $listo 'arranque de aplicación de pruebas'
    Assert-Igual 302 (Enviar-Formulario $admin '/Usuarios/Login' @{ CorreoElectronico=$correoAdmin; Contrasena=$clave }).Codigo 'sesión de fixture admin'
    Assert-Igual 302 (Enviar-Formulario $autor '/Usuarios/Login' @{ CorreoElectronico=$correoAutor; Contrasena=$clave }).Codigo 'sesión de fixture autor'
    Assert-Igual 302 (Enviar-Formulario $visitante '/Usuarios/Login' @{ CorreoElectronico=$correoVisitante; Contrasena=$clave }).Codigo 'sesión de fixture visitante'
    foreach ($ruta in '/Contenidos', '/Cuentas', '/Moderacion') {
        Assert-Igual 403 (Solicitar $autor $ruta).Codigo "administración $ruta rechaza Usuario"
    }

    $tipo = Escalar 'SELECT MIN(IdTipoContenido) FROM dbo.TipoContenido'
    $clase = Escalar 'SELECT MIN(IdClasificacion) FROM dbo.ClasificacionEdad'
    $genero = Escalar 'SELECT MIN(IdGenero) FROM dbo.Genero'
    $otroGenero = Escalar 'SELECT MAX(IdGenero) FROM dbo.Genero'
    $datos = @{
        Titulo='Duracion03'; Descripcion='Ficha de prueba'; FechaLanzamiento='2024-01-02'; DuracionMinutos=''
        IdTipoContenido=$tipo; IdClasificacion=$clase; 'GenerosSeleccionados[0]'=$genero
    }
    foreach ($duracion in 0,-1) {
        $datos.DuracionMinutos = $duracion
        $resultado = Enviar-Formulario $admin '/Contenidos/Create' $datos
        Assert-Igual 200 $resultado.Codigo 'duración inválida vuelve al formulario'
        Assert-Igual $true $resultado.Html.Contains('La duración debe ser mayor que cero.') 'mensaje de duración inválida'
    }
    Assert-Igual 0 (Escalar "SELECT COUNT(*) FROM dbo.Contenido WHERE Titulo='Duracion03'") 'duración inválida nunca se persiste'
    $datos.DuracionMinutos = ''
    Assert-Igual 302 (Enviar-Formulario $admin '/Contenidos/Create' $datos).Codigo 'alta con duración vacía'
    $id = Escalar "SELECT IdContenido FROM dbo.Contenido WHERE Titulo='Duracion03'"
    $fila = @{ '@C' = $id }
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Contenido WHERE IdContenido=@C AND DuracionMinutos IS NULL' $fila) 'duración vacía persistida como NULL'
    $ficha = "/Catalogo/Detalle/$id"
    Assert-Igual $false (Solicitar $anonimo $ficha).Html.Contains('<dt>Duración</dt>') 'ficha omite duración vacía'

    $relacion = Escalar 'SELECT IdContenidoGenero FROM dbo.ContenidoGenero WHERE IdContenido=@C AND IdGenero=@G' @{ '@C'=$id; '@G'=$genero }
    Assert-Igual $true ($relacion -is [int]) 'asociación de género persistida'
    $datos.DuracionMinutos = 42
    $datos.Descripcion = 'Ficha de prueba editada'
    $datos['GenerosSeleccionados[1]'] = $otroGenero
    Assert-Igual 302 (Enviar-Formulario $admin "/Contenidos/Edit/$id" $datos).Codigo 'edición con duración positiva'
    Assert-Igual 42 (Escalar 'SELECT DuracionMinutos FROM dbo.Contenido WHERE IdContenido=@C' $fila) 'duración positiva persistida'
    Assert-Igual $true (Solicitar $anonimo $ficha).Html.Contains('42 minutos') 'ficha muestra duración positiva'
    Assert-Igual $relacion (Escalar 'SELECT IdContenidoGenero FROM dbo.ContenidoGenero WHERE IdContenido=@C AND IdGenero=@G' @{ '@C'=$id; '@G'=$genero }) 'editar conserva relaciones seleccionadas'
    Assert-Igual 2 (Escalar 'SELECT COUNT(*) FROM dbo.ContenidoGenero WHERE IdContenido=@C' $fila) 'edición asocia un género adicional'
    Assert-ErrorSql 547 { Ejecutar 'UPDATE dbo.Contenido SET DuracionMinutos=0 WHERE IdContenido=@C' $fila } 'CHECK SQL de duración positiva'
    Assert-Igual 403 (Enviar-Formulario $autor "/Contenidos/Estado/$id" @{ activo='false' } '/Resenas/Create').Codigo 'Usuario no puede desactivar contenido'
    Write-Host 'PASS permisos de administración, duración opcional y conservación de géneros.'

    Probar-Catalogo $tipo $genero $otroGenero $clase
    Probar-Visibilidad $id
    Write-Host "Comprobaciones de 03 completadas. Base aislada conservada: $nombre."
}
finally {
    foreach ($clienteHttp in $clientes) { $clienteHttp.Dispose() }
    if ($servidor -and !$servidor.HasExited) { Stop-Process -InputObject $servidor }
    if ($conexion) { $conexion.Dispose() }
    $env:ConnectionStrings__DefaultConnection = $cadenaAnterior
}
