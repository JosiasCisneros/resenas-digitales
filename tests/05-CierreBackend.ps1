$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $raiz 'scripts/Configuracion-Local.ps1')
. (Join-Path $PSScriptRoot '02-Resenas-Sql.ps1')
. (Join-Path $PSScriptRoot '02-Resenas-Http.ps1')
$config = Get-ConfiguracionLocal
$cadenaAnterior = $env:ConnectionStrings__DefaultConnection
$claveAnterior = $env:RESENAS_ADMIN_PASSWORD
$nombre = "ResenasDigitales_Demo_$([Guid]::NewGuid().ToString('N'))"
$proyecto = Join-Path $raiz 'src/ResenasContenidoDigitalWeb'
$dll = Join-Path $proyecto 'bin/Debug/net8.0/ResenasContenidoDigitalWeb.dll'
$preparar = Join-Path $raiz 'scripts/Preparar-Demo.ps1'
$ejemplos = Join-Path $raiz 'scripts/Cargar-EjemplosDemo.ps1'
$url = 'http://127.0.0.1:5186'
$produccion = 'http://127.0.0.1:5188'
$clientes = [Collections.Generic.List[System.Net.Http.HttpClient]]::new()
$red = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
$script:demoJob = $null
$servidor = $null
$conexion = $null

function Esperar-Arranque([string]$ruta) {
    for ($intento = 0; $intento -lt 40; $intento++) {
        try {
            if ((Solicitar $anonimo $ruta).Codigo -eq 200) { return }
        }
        catch { Start-Sleep -Milliseconds 250 }
    }
    throw 'No respondió la aplicación de verificación.'
}

function Iniciar-DemoLocal {
    $script:demoJob = Start-Job -ArgumentList $raiz -ScriptBlock {
        param($raiz)
        Set-Location -LiteralPath $raiz
        .\scripts\Iniciar-Demo.ps1
    }
    Esperar-Arranque '/Usuarios/Login'
}

function Detener-DemoLocal {
    if (!$script:demoJob) { return }
    Stop-Job -Job $script:demoJob
    Remove-Job -Job $script:demoJob
    $script:demoJob = $null

    if ($red.GetActiveTcpListeners().Port -contains 5186) {
        $listener = Get-NetTCPConnection -LocalAddress '127.0.0.1' -LocalPort 5186 -State Listen
        $app = Get-Process -Id $listener.OwningProcess
        $esperado = (Resolve-Path (Join-Path $proyecto 'bin/Debug/net8.0/ResenasContenidoDigitalWeb.exe')).Path
        if ($app.Path -eq $esperado) {
            Stop-Process -InputObject $app
            $null = $app.WaitForExit(3000)
        }
    }
    Assert-Igual $false ($red.GetActiveTcpListeners().Port -contains 5186) 'servidor local detenido'
}

function Assert-ErrorGenerico($respuesta, [string]$caso) {
    Assert-Igual 500 $respuesta.Codigo $caso
    Assert-Igual $true $respuesta.Html.Contains('No se pudo completar la solicitud') 'vista de error genérica'
    Assert-Igual $false ($respuesta.Html -match 'SqlException|DatabaseException|Invalid object name|ConnectionStrings|Stack Trace') 'sin detalles técnicos en respuesta'
}

try {
    Assert-Igual $true (Test-Path -LiteralPath $dll) 'compilar antes de comprobar'
    Assert-Igual $false ($red.GetActiveTcpListeners().Port -contains 5186) 'puerto de demo disponible'
    Assert-Igual $false ($red.GetActiveTcpListeners().Port -contains 5188) 'puerto de comprobación de errores disponible'
    $config['Initial Catalog'] = $nombre
    $env:ConnectionStrings__DefaultConnection = $config.ConnectionString
    $correoAdmin = 'admin-demo@example.test'
    $correoUsuario = 'usuario-demo@example.test'
    $claveAdmin = [Guid]::NewGuid().ToString('N')
    $claveUsuario = [Guid]::NewGuid().ToString('N')
    $env:RESENAS_ADMIN_PASSWORD = $claveAdmin
    & $preparar -CorreoAdministrador $correoAdmin
    $env:RESENAS_ADMIN_PASSWORD = $claveAnterior

    $conexion = [System.Data.SqlClient.SqlConnection]::new($config.ConnectionString)
    $conexion.Open()
    $anonimo = Nueva-Sesion
    $admin = Nueva-Sesion
    $usuario = Nueva-Sesion
    Iniciar-DemoLocal

    Assert-Igual 302 (Enviar-Formulario $admin '/Usuarios/Login' @{
        CorreoElectronico=$correoAdmin; Contrasena=$claveAdmin
    }).Codigo 'inicio de Administrador en la demo'
    Assert-Igual 200 (Solicitar $admin '/Contenidos/Create').Codigo 'alta de contenido disponible para Administrador'
    Assert-Igual 302 (Enviar-Formulario $usuario '/Usuarios/Create' @{
        NombreUsuario='Persona ficticia'; CorreoElectronico=$correoUsuario; Contrasena=$claveUsuario
    }).Codigo 'crear la cuenta Usuario de demo'
    Assert-Igual 302 (Enviar-Formulario $usuario '/Usuarios/Login' @{
        CorreoElectronico=$correoUsuario; Contrasena=$claveUsuario
    }).Codigo 'inicio de Usuario en la demo'

    & $ejemplos -CorreoUsuario $correoUsuario
    $contenido = Escalar "SELECT IdContenido FROM dbo.Contenido WHERE Titulo='Ejemplo: Brújula de papel'"
    $idResena = Escalar 'SELECT IdResena FROM dbo.Resena WHERE IdContenido=@C' @{ '@C'=$contenido }
    $idLista = Escalar "SELECT IdLista FROM dbo.ListaPersonal WHERE NombreLista=N'Ejemplo: Mi próxima función'"
    $ficha = "/Catalogo/Detalle/$contenido"
    $lista = "/Listas/Detalle/$idLista"
    $editar = "/Resenas/Edit/$idResena"
    Assert-Igual $true (Solicitar $anonimo '/Catalogo').Html.Contains('Ejemplo: Jardín de órbitas') 'catálogo contiene ejemplos'
    Assert-Igual $true (Solicitar $anonimo $ficha).Html.Contains('La exploración y el estilo de animación') 'la ficha muestra la reseña de ejemplo'
    Assert-Igual 302 (Enviar-Formulario $usuario $editar @{ Calificacion=9; Comentario='Reseña editada durante la demo' }).Codigo 'edición propia en demo'
    Assert-Igual ([decimal]9) (Escalar 'SELECT PromedioCalificacion FROM dbo.Contenido WHERE IdContenido=@C' @{ '@C'=$contenido }) 'promedio de la demo actualizado'
    Assert-Igual $true (Solicitar $usuario $lista).Html.Contains('Ejemplo: Brújula de papel') 'lista propia contiene el ejemplo'
    Assert-Igual 404 (Solicitar $admin $lista).Codigo 'la lista de ejemplo es privada'
    $reporte = Solicitar $admin '/Reportes'
    Assert-Igual 200 $reporte.Codigo 'dashboard administra datos de la demo'
    Assert-Igual $true $reporte.Html.Contains('Persona ficticia') 'dashboard conserva participación'
    Assert-Igual $false $reporte.Html.Contains($correoUsuario) 'dashboard omite direcciones de correo'
    Write-Host 'PASS demo integrada con ambos roles, catálogo, reseña, edición/promedio y lista privada.'

    Detener-DemoLocal
    $snapshot = Escalar @"
SELECT CONCAT((SELECT COUNT(*) FROM dbo.Contenido), '/', (SELECT COUNT(*) FROM dbo.Resena),
    '/', (SELECT COUNT(*) FROM dbo.ListaPersonal), '/', (SELECT COUNT(*) FROM dbo.ListaDetalle),
    '/', (SELECT COUNT(*) FROM dbo.Usuario), '/', (SELECT COUNT(*) FROM dbo.VersionBase));
"@
    & $preparar
    & $ejemplos -CorreoUsuario $correoUsuario
    Assert-Igual $snapshot (Escalar @"
SELECT CONCAT((SELECT COUNT(*) FROM dbo.Contenido), '/', (SELECT COUNT(*) FROM dbo.Resena),
    '/', (SELECT COUNT(*) FROM dbo.ListaPersonal), '/', (SELECT COUNT(*) FROM dbo.ListaDetalle),
    '/', (SELECT COUNT(*) FROM dbo.Usuario), '/', (SELECT COUNT(*) FROM dbo.VersionBase));
"@) 'preparación y ejemplos repetidos conservan filas'
    Iniciar-DemoLocal
    Assert-Igual $true (Solicitar $anonimo $ficha).Html.Contains('Reseña editada durante la demo') 'reseña editada persiste tras reiniciar'
    Assert-Igual $true (Solicitar $usuario $lista).Html.Contains('Ejemplo: Brújula de papel') 'lista persiste tras reiniciar'
    Detener-DemoLocal
    Write-Host 'PASS repetición de preparación, recarga de ejemplos y un reinicio de la demo.'

    $servidor = Start-Process -FilePath (Get-Command dotnet).Source -ArgumentList @(
        ('"{0}"' -f $dll), '--environment', 'Production', '--urls', $produccion
    ) -WorkingDirectory $proyecto -WindowStyle Hidden -PassThru
    Esperar-Arranque "$produccion/Usuarios/Login"

    Ejecutar "EXEC sys.sp_rename N'dbo.Contenido', N'Contenido_Fallo05', N'OBJECT';"
    try {
        $respuesta = Solicitar $usuario "$produccion/Resenas/Create"
        Assert-Igual 503 $respuesta.Codigo 'fallo de carga del selector'
        Assert-Igual $true $respuesta.Html.Contains('No fue posible cargar los contenidos disponibles.') 'aviso de fallo del selector'
        Assert-Igual $false ($respuesta.Html -match 'No hay contenidos disponibles|id="IdContenido"|Invalid object name') 'fallo distinto de vacío y sin ID manual'
        Assert-ErrorGenerico (Solicitar $anonimo "$produccion/Catalogo") 'error de SQL en ficha de producción'
    }
    finally {
        Ejecutar "EXEC sys.sp_rename N'dbo.Contenido_Fallo05', N'Contenido', N'OBJECT';"
    }

    Ejecutar "EXEC sys.sp_rename N'dbo.Usuario', N'Usuario_Fallo05', N'OBJECT';"
    try {
        Assert-ErrorGenerico (Solicitar $usuario "$produccion/Listas/Crear" @{ Nombre='Solicitud sin persistir' }) 'error durante autenticación en POST'
    }
    finally {
        Ejecutar "EXEC sys.sp_rename N'dbo.Usuario_Fallo05', N'Usuario', N'OBJECT';"
    }
    Assert-Igual 200 (Solicitar $usuario "$produccion$lista").Codigo 'lectura restaurada al recuperar SQL'
    Write-Host 'PASS errores controlados en modo Production, incluido fallo al validar cookie en un POST.'
    Write-Host "Demo aislada conservada: $nombre."
}
finally {
    foreach ($cliente in $clientes) { $cliente.Dispose() }
    if ($servidor -and !$servidor.HasExited) { Stop-Process -InputObject $servidor }
    Detener-DemoLocal
    if ($conexion) { $conexion.Dispose() }
    $env:ConnectionStrings__DefaultConnection = $cadenaAnterior
    $env:RESENAS_ADMIN_PASSWORD = $claveAnterior
}
