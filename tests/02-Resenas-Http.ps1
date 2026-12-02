function Nueva-Sesion {
    $handler = [System.Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect = $false
    $handler.UseProxy = $false
    $cliente = [System.Net.Http.HttpClient]::new($handler)
    $cliente.BaseAddress = [Uri]$url
    $cliente.Timeout = [TimeSpan]::FromSeconds(3)
    $clientes.Add($cliente)
    return $cliente
}

function Solicitar($cliente, [string]$ruta, [hashtable]$datos) {
    $contenido = $null
    try {
        if ($null -eq $datos) {
            $respuesta = $cliente.GetAsync($ruta).GetAwaiter().GetResult()
        }
        else {
            $campos = [Collections.Generic.Dictionary[string,string]]::new()
            foreach ($campo in $datos.GetEnumerator()) {
                $campos.Add([string]$campo.Key, [string]$campo.Value)
            }
            $contenido = [System.Net.Http.FormUrlEncodedContent]::new($campos)
            $respuesta = $cliente.PostAsync($ruta, $contenido).GetAwaiter().GetResult()
        }
        try {
            return [pscustomobject]@{
                Codigo = [int]$respuesta.StatusCode
                Destino = [string]$respuesta.Headers.Location
                Html = [Net.WebUtility]::HtmlDecode($respuesta.Content.ReadAsStringAsync().GetAwaiter().GetResult())
            }
        }
        finally { $respuesta.Dispose() }
    }
    finally { if ($contenido) { $contenido.Dispose() } }
}

function Enviar-Formulario($cliente, [string]$ruta, [hashtable]$datos, [string]$formulario = $ruta) {
    $pantalla = Solicitar $cliente $formulario
    Assert-Igual 200 $pantalla.Codigo 'formulario HTTP de prueba'
    $token = [regex]::Match($pantalla.Html, '<input\b(?=[^>]*\bname="__RequestVerificationToken")(?=[^>]*\bvalue="([^"]+)")[^>]*>')
    Assert-Igual $true $token.Success 'token del formulario HTTP de prueba'
    $datos['__RequestVerificationToken'] = $token.Groups[1].Value
    return Solicitar $cliente $ruta $datos
}

function Probar-FlujoResenas($cliente, $otroCliente, [int]$autor, [int]$otro) {
    $formularioContenido = Solicitar $otroCliente '/Contenidos/Create'
    Assert-Igual $false $formularioContenido.Html.Contains('name="PromedioCalificacion"') 'se retiró el campo de promedio del formulario'
    $tituloNuevo = 'Contenido con promedio manipulado'
    $resultado = Enviar-Formulario $otroCliente '/Contenidos/Create' @{
        Titulo = $tituloNuevo; Descripcion = 'Valor ficticio'; FechaLanzamiento = '2024-01-01'; DuracionMinutos = 60
        IdTipoContenido = Escalar 'SELECT MIN(IdTipoContenido) FROM dbo.TipoContenido'
        IdClasificacion = Escalar 'SELECT MIN(IdClasificacion) FROM dbo.ClasificacionEdad'
        PromedioCalificacion = 10
    }
    Assert-Igual 302 $resultado.Codigo 'alta de contenido sin promedio editable'
    Assert-Igual ([decimal]0) (Escalar 'SELECT PromedioCalificacion FROM dbo.Contenido WHERE Titulo=@Titulo' @{ '@Titulo'=$tituloNuevo }) 'promedio manipulado se ignora al crear contenido'

    $reporte = Solicitar $otroCliente '/Reportes'
    Assert-Igual 200 $reporte.Codigo 'reporte con promedio'
    Assert-Igual $true ($reporte.Html -match ('<td>' + [regex]::Escape($tituloNuevo) + '</td>[\s\S]*?<td>Sin reseñas</td>')) 'reporte muestra Sin reseñas para un contenido nuevo'

    $idContenido = Crear-Contenido 'Contenido sin votos para HTTP'
    Assert-Igual $true (Solicitar $cliente '/Resenas/Create').Html.Contains('Contenido sin votos para HTTP (Sin reseñas)') 'estado sin votos en la interfaz'
    foreach ($puntos in '0', '11', '1.5') {
        $respuesta = Enviar-Formulario $cliente '/Resenas/Create' @{
            IdContenido = $idContenido; Calificacion = $puntos; Comentario = 'Inválida HTTP'
        }
        Assert-Igual 200 $respuesta.Codigo "respuesta a calificación inválida $puntos"
    }
    foreach ($texto in '  ', ('x' * 501)) {
        $respuesta = Enviar-Formulario $cliente '/Resenas/Create' @{
            IdContenido = $idContenido; Calificacion = 5; Comentario = $texto
        }
        Assert-Igual 200 $respuesta.Codigo 'comentario inválido'
    }
    Assert-Igual 0 (Escalar 'SELECT COUNT(*) FROM dbo.Resena WHERE IdContenido=@C' @{ '@C' = $idContenido }) 'entradas HTTP inválidas no se guardan'

    $respuesta = Enviar-Formulario $cliente '/Resenas/Create' @{
        IdContenido = $idContenido; Calificacion = 1; Comentario = 'Límite HTTP inferior'; IdUsuario = $otro
    }
    Assert-Igual 302 $respuesta.Codigo 'límite inferior válido'
    $idResena = Escalar 'SELECT IdResena FROM dbo.Resena WHERE IdContenido=@C AND IdUsuario=@U' @{ '@C' = $idContenido; '@U' = $autor }
    Assert-Igual $true ($idResena -is [int]) 'autor y reseña persistidos'
    Assert-Igual ([decimal]1) (Escalar 'SELECT PromedioCalificacion FROM dbo.Contenido WHERE IdContenido=@C' @{ '@C' = $idContenido }) 'promedio tras publicar'

    $ruta = "/Resenas/Edit/$idResena"
    Assert-Igual 404 (Solicitar $otroCliente $ruta).Codigo 'edición ajena por GET'
    Assert-Igual 404 (Enviar-Formulario $otroCliente $ruta @{ Calificacion = 3; Comentario = 'Ajena' } '/Resenas/Create').Codigo 'edición ajena por POST'
    Assert-Igual $false (Solicitar $otroCliente '/Resenas').Html.Contains('Límite HTTP inferior') 'consulta propia omite reseña ajena'
    Assert-Igual 1 (Escalar 'SELECT Calificacion FROM dbo.Resena WHERE IdResena=@R' @{ '@R' = $idResena }) 'intento ajeno no altera fila'

    $original = Escalar 'SELECT FechaResena FROM dbo.Resena WHERE IdResena=@R' @{ '@R' = $idResena }
    $respuesta = Enviar-Formulario $cliente $ruta @{
        Calificacion = 10; Comentario = ('á' * 500); IdResena = 0; IdUsuario = $otro; IdContenido = 0; EstadoVisible = 'false'
    }
    Assert-Igual 302 $respuesta.Codigo 'edición propia y límite superior'
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Resena WHERE IdResena=@R AND IdContenido=@C AND IdUsuario=@U AND EstadoVisible=1 AND FechaResena=@F AND Calificacion=10 AND Comentario=@Comentario AND DATALENGTH(Comentario)=1000' @{
        '@R' = $idResena; '@C' = $idContenido; '@U' = $autor; '@F' = $original; '@Comentario' = ('á' * 500)
    }) 'edición conserva identidad, contenido, autor, fecha y visibilidad'
    Assert-Igual ([decimal]10) (Escalar 'SELECT PromedioCalificacion FROM dbo.Contenido WHERE IdContenido=@C' @{ '@C' = $idContenido }) 'promedio tras editar'

    $duplicada = Enviar-Formulario $cliente '/Resenas/Create' @{
        IdContenido = $idContenido; Calificacion = 4; Comentario = 'Duplicada HTTP'
    }
    Assert-Igual 200 $duplicada.Codigo 'duplicado se devuelve al formulario'
    Assert-Igual $true $duplicada.Html.Contains('Ya publicaste una reseña para este contenido.') 'mensaje comprensible de duplicado'

    Ejecutar 'UPDATE dbo.Contenido SET EstadoActivo=0 WHERE IdContenido=@C' @{ '@C' = $idContenido }
    $respuesta = Enviar-Formulario $otroCliente '/Resenas/Create' @{
        IdContenido = $idContenido; Calificacion = 7; Comentario = 'Contenido inactivo HTTP'
    }
    Assert-Igual $true $respuesta.Html.Contains('El contenido seleccionado no está disponible.') 'alta rechaza contenido inactivo'
    $respuesta = Enviar-Formulario $cliente $ruta @{ Calificacion=7; Comentario='Edición en contenido inactivo HTTP'; EstadoVisible='false' }
    Assert-Igual 302 $respuesta.Codigo 'edición propia admite contenido inactivo'
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Resena WHERE IdResena=@R AND IdContenido=@C AND IdUsuario=@U AND Calificacion=7 AND EstadoVisible=1' @{ '@R'=$idResena; '@C'=$idContenido; '@U'=$autor }) 'edición en contenido inactivo conserva identidad y visibilidad'

    Ejecutar 'UPDATE dbo.Usuario SET EstadoActivo=0 WHERE IdUsuario=@U' @{ '@U' = $otro }
    Assert-Igual 302 (Solicitar $otroCliente '/Resenas/Create' @{
        IdContenido = $idContenido; Calificacion = 7; Comentario = 'Cuenta inactiva HTTP'
    }).Codigo 'escritura HTTP con cuenta inactiva'
    Ejecutar 'UPDATE dbo.Usuario SET EstadoActivo=1 WHERE IdUsuario=@U' @{ '@U' = $otro }
    Write-Host 'PASS flujo MVC acotado, límites 1/10, 0/11/fracción, comentario, propiedad, duplicado y contenido/cuenta inactivos.'
}
