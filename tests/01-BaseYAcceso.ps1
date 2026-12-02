$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $raiz 'scripts/Configuracion-Local.ps1')
$config = Get-ConfiguracionLocal -Pruebas
$cadenaOriginal = $env:ConnectionStrings__DefaultConnection
$claveAdminOriginal = $env:RESENAS_ADMIN_PASSWORD
$idPrueba = [Guid]::NewGuid().ToString('N')
$config['Initial Catalog'] = "ResenasDigitales_Pruebas_$idPrueba"
$env:ConnectionStrings__DefaultConnection = $config.ConnectionString

$preparar = Join-Path $raiz 'scripts/Preparar-Demo.ps1'
$proyecto = Join-Path $raiz 'src/ResenasContenidoDigitalWeb'
$dll = Join-Path $proyecto 'bin/Debug/net8.0/ResenasContenidoDigitalWeb.dll'
$baseUrl = 'http://127.0.0.1:5187'
$clave = [Guid]::NewGuid().ToString('N')
$correoNormal = 'normal@example.test'
$correoManipulado = 'manipulado@example.test'
$correoAdmin = 'admin@example.test'
$servidor = $null
$sql = $null
$clientes = [Collections.Generic.List[System.Net.Http.HttpClient]]::new()

function Assert-Igual($esperado, $real, [string]$caso) {
    if ($esperado -ne $real) {
        throw "Falló $caso. Esperado: $esperado. Recibido: $real."
    }
}

function Assert-Cierto([bool]$condicion, [string]$caso) {
    if (!$condicion) { throw "Falló $caso." }
}

function New-Cliente {
    $handler = [System.Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect = $false
    $handler.UseProxy = $false
    $cliente = [System.Net.Http.HttpClient]::new($handler)
    $cliente.BaseAddress = [Uri]$baseUrl
    $cliente.Timeout = [TimeSpan]::FromSeconds(4)
    $clientes.Add($cliente)
    return $cliente
}

function Invoke-Solicitud($cliente, [string]$ruta, [hashtable]$formulario) {
    $contenido = $null
    if ($null -ne $formulario) {
        $campos = [Collections.Generic.Dictionary[string,string]]::new()
        foreach ($campo in $formulario.GetEnumerator()) {
            $campos.Add([string]$campo.Key, [string]$campo.Value)
        }
        $contenido = [System.Net.Http.FormUrlEncodedContent]::new($campos)
    }
    try {
        $respuesta = if ($contenido) {
            $cliente.PostAsync($ruta, $contenido).GetAwaiter().GetResult()
        }
        else {
            $cliente.GetAsync($ruta).GetAwaiter().GetResult()
        }
        try {
            return [pscustomobject]@{
                Codigo = [int]$respuesta.StatusCode
                Destino = [string]$respuesta.Headers.Location
                Html = $respuesta.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            }
        }
        finally {
            $respuesta.Dispose()
        }
    }
    finally {
        if ($contenido) { $contenido.Dispose() }
    }
}

function Invoke-Formulario($cliente, [string]$ruta, [hashtable]$campos, [string]$pagina = $ruta) {
    $respuesta = Invoke-Solicitud $cliente $pagina
    Assert-Igual 200 $respuesta.Codigo 'carga del formulario'
    $token = [regex]::Match($respuesta.Html, '<input\b(?=[^>]*\bname="__RequestVerificationToken")(?=[^>]*\bvalue="([^"]+)")[^>]*>')
    Assert-Cierto $token.Success 'presencia del token antifalsificación'
    $campos['__RequestVerificationToken'] = [Net.WebUtility]::HtmlDecode($token.Groups[1].Value)
    return Invoke-Solicitud $cliente $ruta $campos
}

function Invoke-Login($cliente, [string]$correo, [string]$contrasena, [string]$destino) {
    return Invoke-Formulario $cliente '/Usuarios/Login' @{
        CorreoElectronico = $correo
        Contrasena = $contrasena
        ReturnUrl = $destino
    }
}

function Invoke-Escalar([string]$consulta, [hashtable]$parametros = @{}) {
    $comando = $sql.CreateCommand()
    $comando.CommandText = $consulta
    try {
        foreach ($parametro in $parametros.GetEnumerator()) {
            $null = $comando.Parameters.AddWithValue($parametro.Key, $parametro.Value)
        }
        return $comando.ExecuteScalar()
    }
    finally {
        $comando.Dispose()
    }
}

try {
    Assert-Cierto (!(Get-NetTCPConnection -LocalPort 5187 -State Listen -ErrorAction SilentlyContinue)) 'puerto de pruebas libre'
    Assert-Cierto (Test-Path -LiteralPath $dll) 'compila la solución antes de ejecutar las pruebas'
    $env:RESENAS_ADMIN_PASSWORD = $clave
    & $preparar -Pruebas -CorreoAdministrador $correoAdmin
    $sql = [System.Data.SqlClient.SqlConnection]::new($config.ConnectionString)
    $sql.Open()

    $servidor = Start-Process -FilePath (Get-Command dotnet).Source -ArgumentList @(
        ('"{0}"' -f $dll), '--environment', 'Development', '--urls', $baseUrl
    ) -WorkingDirectory $proyecto -WindowStyle Hidden -PassThru
    $anonimo = New-Cliente
    $listo = $false
    for ($intento = 0; $intento -lt 20 -and !$servidor.HasExited; $intento++) {
        try {
            $listo = (Invoke-Solicitud $anonimo '/').Codigo -eq 200
        }
        catch {
            Start-Sleep -Milliseconds 250
        }
        if ($listo) { break }
    }
    Assert-Cierto ($listo -and !$servidor.HasExited) 'arranque de la aplicación de pruebas'

    $respuesta = Invoke-Solicitud $anonimo '/Contenidos/Create'
    Assert-Igual 302 $respuesta.Codigo 'ADMIN rechaza anónimo'
    Assert-Cierto ($respuesta.Destino -match '/Usuarios/Login\?ReturnUrl=') 'desafío de autenticación para ADMIN'
    Assert-Igual 302 (Invoke-Solicitud $anonimo '/Resenas/Create').Codigo 'reseñas exige sesión'

    $registro = @{ NombreUsuario = 'Cuenta de prueba'; CorreoElectronico = $correoNormal; Contrasena = $clave }
    Assert-Igual 400 (Invoke-Solicitud $anonimo '/Usuarios/Create' $registro).Codigo 'registro sin token'
    $respuesta = Invoke-Formulario $anonimo '/Usuarios/Create' $registro
    Assert-Igual 302 $respuesta.Codigo 'registro normal'
    Assert-Igual '/Usuarios/Login' $respuesta.Destino 'destino tras registro'
    $respuesta = Invoke-Formulario $anonimo '/Usuarios/Create' @{
        NombreUsuario = 'Cuenta manipulada'
        CorreoElectronico = $correoManipulado
        Contrasena = $clave
        IdRol = 2
        NombreRol = 'Administrador'
        Rol = 'Administrador'
        EstadoActivo = 'false'
    }
    Assert-Igual 302 $respuesta.Codigo 'registro con campos ajenos al formulario'

    $rol = 'SELECT r.NombreRol FROM dbo.Usuario u JOIN dbo.Rol r ON r.IdRol = u.IdRol WHERE u.CorreoElectronico = @Correo AND u.EstadoActivo = 1'
    Assert-Igual 'Usuario' (Invoke-Escalar $rol @{ '@Correo' = $correoNormal }) 'rol normal persistido'
    Assert-Igual 'Usuario' (Invoke-Escalar $rol @{ '@Correo' = $correoManipulado }) 'rol manipulado ignorado'
    Assert-Igual 'Administrador' (Invoke-Escalar $rol @{ '@Correo' = $correoAdmin }) 'rol del administrador opcional'
    $cuentasConHash = Invoke-Escalar "SELECT COUNT(*) FROM dbo.Usuario WHERE ContrasenaHash LIKE 'AQAAAA%' AND LEN(ContrasenaHash) >= 80"
    Assert-Igual 3 $cuentasConHash 'formato persistido de PasswordHasher V3'
    Assert-Igual 1 (Invoke-Escalar "SELECT CASE WHEN COL_LENGTH('dbo.Usuario', 'Contrasena') IS NULL AND NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name <> '##MS_DatabaseMasterKey##') THEN 1 ELSE 0 END") 'esquema sin credencial heredada ni claves de cifrado de usuario'
    Write-Host 'PASS registro normal y manipulado, roles, esquema y persistencia del hash.'

    $usuario = New-Cliente
    $respuesta = Invoke-Login $usuario $correoNormal ([Guid]::NewGuid().ToString('N'))
    $mensajeCredenciales = 'El correo o la contraseña no son válidos.'
    Assert-Igual 200 $respuesta.Codigo 'login incorrecto'
    Assert-Cierto ([Net.WebUtility]::HtmlDecode($respuesta.Html).Contains($mensajeCredenciales)) 'mensaje genérico de credenciales'
    Assert-Igual 302 (Invoke-Solicitud $usuario '/Resenas/Create').Codigo 'login incorrecto sin sesión'

    $respuesta = Invoke-Login $usuario $correoNormal $clave '/Resenas/Create'
    Assert-Igual 302 $respuesta.Codigo 'login válido'
    Assert-Igual '/Resenas/Create' $respuesta.Destino 'retorno local aceptado'
    Assert-Igual 403 (Invoke-Solicitud $usuario '/Contenidos/Create').Codigo 'ADMIN rechaza Usuario'
    Assert-Igual 403 (Invoke-Solicitud $usuario '/Contenidos/Create' @{}).Codigo 'ADMIN rechaza POST de Usuario'

    $admin = New-Cliente
    $respuesta = Invoke-Login $admin $correoAdmin $clave '//externo.example.test/salida'
    Assert-Igual 302 $respuesta.Codigo 'login del administrador'
    Assert-Igual '/' $respuesta.Destino 'retorno externo descartado'
    Assert-Igual 200 (Invoke-Solicitud $admin '/Contenidos/Create').Codigo 'ADMIN autoriza Administrador'
    $reporte = Invoke-Solicitud $admin '/Reportes'
    Assert-Igual 200 $reporte.Codigo 'reporte administrativo'
    Assert-Cierto (!$reporte.Html.Contains('Contenidos en listas personales')) 'reporte sin sección de listas privadas'
    Assert-Igual 1 (Invoke-Escalar "SELECT CASE WHEN OBJECT_ID('dbo.VW_ContenidosEnListasPersonales', 'V') IS NULL THEN 1 ELSE 0 END") 'ausencia de la vista de listas privadas'

    $contenido = @{
        Titulo = 'Contenido administrativo de prueba'
        Descripcion = 'Dato ficticio'
        FechaLanzamiento = '2024-01-01'
        DuracionMinutos = 90
        IdTipoContenido = Invoke-Escalar 'SELECT MIN(IdTipoContenido) FROM dbo.TipoContenido'
        IdClasificacion = Invoke-Escalar 'SELECT MIN(IdClasificacion) FROM dbo.ClasificacionEdad'
        PromedioCalificacion = 0
    }
    Assert-Igual 302 (Invoke-Formulario $admin '/Contenidos/Create' $contenido).Codigo 'alta administrativa de contenido'
    Assert-Igual 1 (Invoke-Escalar 'SELECT COUNT(*) FROM dbo.Contenido WHERE Titulo = @Titulo' @{ '@Titulo' = $contenido.Titulo }) 'contenido administrativo persistido'
    Assert-Igual 200 (Invoke-Solicitud $admin '/Bitacoras').Codigo 'bitácoras administrativas'
    Write-Host 'PASS login, destinos de retorno y autorización.'

    $consultaId = 'SELECT IdUsuario FROM dbo.Usuario WHERE CorreoElectronico = @Correo'
    $idNormal = Invoke-Escalar $consultaId @{ '@Correo' = $correoNormal }
    $idManipulado = Invoke-Escalar $consultaId @{ '@Correo' = $correoManipulado }
    $idAdmin = Invoke-Escalar $consultaId @{ '@Correo' = $correoAdmin }
    $idContenido = Invoke-Escalar 'SELECT MIN(IdContenido) FROM dbo.Contenido'
    $resena = @{ IdUsuario = $idManipulado; IdContenido = $idContenido; Calificacion = 8; Comentario = 'Reseña de integración' }
    $autor = 'SELECT IdUsuario FROM dbo.Resena WHERE Comentario = @Comentario'

    Assert-Igual 400 (Invoke-Solicitud $usuario '/Resenas/Create' $resena).Codigo 'publicar reseña sin token'
    Assert-Igual 0 (Invoke-Escalar 'SELECT COUNT(*) FROM dbo.Resena') 'POST rechazado no escribe'
    Assert-Igual 302 (Invoke-Formulario $usuario '/Resenas/Create' $resena).Codigo 'reseña del Usuario'
    Assert-Igual $idNormal (Invoke-Escalar $autor @{ '@Comentario' = $resena.Comentario }) 'autor de sesión aunque envíe otro identificador'

    $resenaAdmin = @{ IdUsuario = $idNormal; IdContenido = $idContenido; Calificacion = 9; Comentario = 'Reseña del administrador' }
    Assert-Igual 302 (Invoke-Formulario $admin '/Resenas/Create' $resenaAdmin).Codigo 'reseña del Administrador'
    Assert-Igual $idAdmin (Invoke-Escalar $autor @{ '@Comentario' = $resenaAdmin.Comentario }) 'autor de sesión para Administrador'

    Assert-Igual 405 (Invoke-Solicitud $usuario '/Usuarios/Logout').Codigo 'logout por GET'
    Assert-Igual 400 (Invoke-Solicitud $usuario '/Usuarios/Logout' @{}).Codigo 'logout sin token'
    Assert-Igual 200 (Invoke-Solicitud $usuario '/Resenas/Create').Codigo 'logout rechazado conserva sesión'
    Assert-Igual 302 (Invoke-Formulario $usuario '/Usuarios/Logout' @{} '/').Codigo 'logout con token'
    Assert-Igual 302 (Invoke-Solicitud $usuario '/Resenas/Create').Codigo 'logout elimina sesión'
    Write-Host 'PASS autoría de ambos roles, POST protegido y cierre de sesión.'

    Assert-Igual 1 (Invoke-Escalar 'UPDATE dbo.Usuario SET EstadoActivo = 0 WHERE IdUsuario = @Id; SELECT @@ROWCOUNT;' @{ '@Id' = $idAdmin }) 'desactivación de cuenta de prueba'
    Assert-Igual 302 (Invoke-Solicitud $admin '/Resenas/Create').Codigo 'sesión existente rechazada tras desactivación'
    $respuesta = Invoke-Login $admin $correoAdmin $clave
    Assert-Igual 200 $respuesta.Codigo 'login de cuenta inactiva'
    Assert-Cierto ([Net.WebUtility]::HtmlDecode($respuesta.Html).Contains($mensajeCredenciales)) 'mensaje genérico para cuenta inactiva'
    Assert-Igual 302 (Invoke-Solicitud $admin '/Contenidos/Create').Codigo 'cuenta inactiva no recupera sesión'

    $clave | dotnet $dll crear-administrador-demo $correoNormal
    Assert-Igual 1 $LASTEXITCODE 'administrador opcional rechaza el correo de una cuenta existente'
    Assert-Igual 'Usuario' (Invoke-Escalar $rol @{ '@Correo' = $correoNormal }) 'cuenta normal no elevada'

    & $preparar -Pruebas
    Assert-Igual 2 (Invoke-Escalar 'SELECT COUNT(*) FROM dbo.Resena') 'repreparación conserva reseñas'
    Assert-Igual 3 (Invoke-Escalar 'SELECT COUNT(*) FROM dbo.Usuario') 'repreparación conserva cuentas'
    Write-Host 'PASS desactivación, rechazo de elevación y repreparación sin pérdida.'
    Write-Host "Pruebas completadas. Base aislada conservada: $($config.InitialCatalog)"
}
finally {
    foreach ($cliente in $clientes) { $cliente.Dispose() }
    if ($servidor -and !$servidor.HasExited) { Stop-Process -Id $servidor.Id }
    if ($sql) { $sql.Dispose() }
    $env:ConnectionStrings__DefaultConnection = $cadenaOriginal
    $env:RESENAS_ADMIN_PASSWORD = $claveAdminOriginal
}
