function Probar-Visibilidad([int]$id) {
    $ficha = "/Catalogo/Detalle/$id"
    $consultaAnterior = "/Consultas/ResenasPorContenido?idContenido=$id"
    $paramContenido = @{ '@C' = $id }
    $promedio = 'SELECT PromedioCalificacion FROM dbo.Contenido WHERE IdContenido=@C'
    $idAutor = Escalar 'SELECT IdUsuario FROM dbo.Usuario WHERE CorreoElectronico=@Correo' @{ '@Correo' = $correoAutor }
    $idAdmin = Escalar 'SELECT IdUsuario FROM dbo.Usuario WHERE CorreoElectronico=@Correo' @{ '@Correo' = $correoAdmin }
    $idVisitante = Escalar 'SELECT IdUsuario FROM dbo.Usuario WHERE CorreoElectronico=@Correo' @{ '@Correo' = $correoVisitante }
    Ejecutar @"
EXEC dbo.sp_InsertResena @A, @C, 8, N'Comentario para moderar';
EXEC dbo.sp_InsertResena @V, @C, 4, N'Comentario que sigue visible';
INSERT dbo.ListaPersonal (IdUsuario, NombreLista) VALUES (@A, 'Historial ficticio');
DECLARE @Lista int = CONVERT(int, SCOPE_IDENTITY());
INSERT dbo.ListaDetalle (IdLista, IdContenido) VALUES (@Lista, @C);
"@ @{ '@A' = $idAutor; '@V' = $idVisitante; '@C' = $id }

    $idResena = Escalar 'SELECT IdResena FROM dbo.Resena WHERE IdContenido=@C AND IdUsuario=@A' @{ '@C' = $id; '@A' = $idAutor }
    $datosResena = @{ '@R' = $idResena; '@A' = $idAutor; '@C' = $id }
    $rutaResena = "/Resenas/Edit/$idResena"
    $moderacion = "/Moderacion/Visibilidad/$idResena"
    $actual = Solicitar $anonimo $ficha
    Assert-Igual 200 $actual.Codigo 'ficha pública directa'
    Assert-Igual $true $actual.Html.Contains('Comentario para moderar') 'reseña visible antes de moderar'
    Assert-Igual $false $actual.Html.Contains($correoAutor) 'ficha pública omite correo'
    Assert-Igual ([decimal]6) (Escalar $promedio $paramContenido) 'promedio inicial de dos reseñas'

    $respuesta = Enviar-Formulario $admin $moderacion @{
        visible = 'false'; Calificacion = 1; Comentario = 'Texto ajeno'; IdUsuario = $idAdmin
    } '/Moderacion'
    Assert-Igual 302 $respuesta.Codigo 'administrador oculta reseña'
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Resena WHERE IdResena=@R AND IdUsuario=@A AND IdContenido=@C AND EstadoVisible=0 AND Calificacion=8 AND Comentario=N''Comentario para moderar''' $datosResena) 'moderar solo cambia visibilidad'
    Assert-Igual ([decimal]4) (Escalar $promedio $paramContenido) 'oculta excluida del promedio'

    $legacy = Solicitar $anonimo $consultaAnterior
    Assert-Igual 302 $legacy.Codigo 'consulta heredada redirige'
    Assert-Igual $ficha $legacy.Destino 'destino público único'
    $oculta = Solicitar $anonimo $legacy.Destino
    Assert-Igual $false $oculta.Html.Contains('Comentario para moderar') 'sin fuga tras acceso directo heredado'
    Assert-Igual $true $oculta.Html.Contains('Comentario que sigue visible') 'la otra reseña permanece pública'
    $legacyPost = Enviar-Formulario $anonimo '/Consultas/ResenasPorContenido' @{ idContenido = $id } '/Usuarios/Login'
    Assert-Igual $ficha $legacyPost.Destino 'POST heredado usa la misma ficha filtrada'
    Assert-Igual 1 (Escalar @"
DECLARE @Resenas TABLE (IdResena int, Nombre nvarchar(100), Titulo varchar(150), Calificacion int, Comentario nvarchar(500), Fecha datetime, Visible bit);
INSERT @Resenas EXEC dbo.sp_ConsultarResenasPorContenido @C;
SELECT COUNT(*) FROM @Resenas;
"@ $paramContenido) 'procedimiento heredado devuelve solo reseñas visibles'
    Assert-Igual $true (Solicitar $autor '/Resenas').Html.Contains('Comentario para moderar') 'autor conserva acceso a su reseña oculta'

    Assert-Igual 302 (Enviar-Formulario $admin $moderacion @{ visible = 'true' } '/Moderacion').Codigo 'administrador restaura la reseña'
    Assert-Igual ([decimal]6) (Escalar $promedio $paramContenido) 'restaurada vuelve al promedio'
    Assert-Igual $true (Solicitar $anonimo $ficha).Html.Contains('Comentario para moderar') 'restaurada vuelve a la ficha'
    Write-Host 'PASS moderación, promedio y filtro de la consulta heredada.'

    $estadoContenido = "/Contenidos/Estado/$id"
    Assert-Igual 302 (Enviar-Formulario $admin $estadoContenido @{ activo = 'false' } '/Contenidos').Codigo 'administrador desactiva contenido'
    Assert-Igual 404 (Solicitar $anonimo $ficha).Codigo 'detalle inactivo excluido'
    Assert-Igual 404 (Solicitar $anonimo (Solicitar $anonimo $consultaAnterior).Destino).Codigo 'acceso heredado a inactivo excluido'
    Assert-Igual $false (Solicitar $anonimo '/Catalogo?titulo=Duracion03').Html.Contains($ficha) 'inactivo excluido de catálogo'
    $lista = @"
SELECT COUNT(*) FROM dbo.ListaDetalle d
JOIN dbo.ListaPersonal l ON l.IdLista=d.IdLista
JOIN dbo.Contenido c ON c.IdContenido=d.IdContenido
WHERE d.IdContenido=@C AND l.IdUsuario=@A AND c.EstadoActivo=@Activo;
"@
    Assert-Igual 1 (Escalar $lista @{ '@C'=$id; '@A'=$idAutor; '@Activo'=$false }) 'lista existente conserva el contenido no disponible'
    Assert-Igual $false (Solicitar $visitante '/Resenas/Create').Html.Contains('Duracion03') 'selector para reseña nueva oculta inactivo'
    $rechazada = Enviar-Formulario $admin '/Resenas/Create' @{ IdContenido=$id; Calificacion=3; Comentario='Alta en inactivo rechazada' }
    Assert-Igual $true $rechazada.Html.Contains('El contenido seleccionado no está disponible.') 'servidor rechaza nuevas reseñas en inactivo'
    Assert-Igual 2 (Escalar 'SELECT COUNT(*) FROM dbo.Resena WHERE IdContenido=@C' $paramContenido) 'intento de alta no cambia filas'

    Assert-Igual 404 (Enviar-Formulario $visitante $rutaResena @{ Calificacion=9; Comentario='Edición ajena' } '/Resenas/Create').Codigo 'solo el autor edita en contenido inactivo'
    Assert-Igual 302 (Enviar-Formulario $autor $rutaResena @{ Calificacion=10; Comentario='Edición propia en inactivo'; EstadoVisible='false' }).Codigo 'edición propia funciona en inactivo'
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Resena WHERE IdResena=@R AND IdUsuario=@A AND IdContenido=@C AND EstadoVisible=1 AND Calificacion=10' $datosResena) 'edición conserva autor, contenido y visibilidad'
    Assert-Igual ([decimal]7) (Escalar $promedio $paramContenido) 'edición en inactivo también recalcula promedio'
    Assert-Igual 302 (Enviar-Formulario $admin $estadoContenido @{ activo = 'true' } '/Contenidos').Codigo 'administrador reactiva contenido'
    Assert-Igual $true (Solicitar $anonimo $ficha).Html.Contains('Edición propia en inactivo') 'reactivación recupera ficha e historial'
    Assert-Igual 1 (Escalar $lista @{ '@C'=$id; '@A'=$idAutor; '@Activo'=$true }) 'entrada histórica vuelve a estar disponible'
    Write-Host 'PASS desactivación y reactivación de contenido, historial y edición propia.'

    $cuentas = Solicitar $admin '/Cuentas'
    Assert-Igual $true $cuentas.Html.Contains($correoAutor) 'cuenta normal aparece en administración'
    Assert-Igual $false $cuentas.Html.Contains($correoAdmin) 'administrador excluido de la gestión de cuentas'
    Assert-Igual 404 (Enviar-Formulario $admin "/Cuentas/Estado/$idAdmin" @{ activo='false' } '/Cuentas').Codigo 'admin protegido ante cambio de estado'
    $estadoCuenta = "/Cuentas/Estado/$idAutor"
    Assert-Igual 302 (Enviar-Formulario $admin $estadoCuenta @{ activo = 'false' } '/Cuentas').Codigo 'administrador desactiva cuenta normal'
    Assert-Igual 302 (Solicitar $autor '/Resenas').Codigo 'sesión desactivada pierde acceso'
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Usuario WHERE IdUsuario=@A AND EstadoActivo=0' @{ '@A' = $idAutor }) 'estado inactivo persistido'
    Assert-Igual $true (Solicitar $anonimo $ficha).Html.Contains('Edición propia en inactivo') 'desactivar cuenta conserva visibilidad de reseñas'
    Assert-Igual 1 (Escalar $lista @{ '@C'=$id; '@A'=$idAutor; '@Activo'=$true }) 'desactivar cuenta conserva listas'
    Assert-Igual 302 (Enviar-Formulario $admin $estadoCuenta @{ activo = 'true' } '/Cuentas').Codigo 'administrador reactiva cuenta normal'
    Assert-Igual 1 (Escalar 'SELECT COUNT(*) FROM dbo.Usuario WHERE IdUsuario=@A AND EstadoActivo=1' @{ '@A' = $idAutor }) 'reactivación persistida'
    Write-Host 'PASS estado de cuenta normal, revocación y conservación de su historial.'
}
