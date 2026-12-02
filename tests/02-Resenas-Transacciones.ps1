function Probar-Transacciones([int]$autor, [int]$otro) {
    $contenido = Crear-Contenido 'Contenido rollback'
    $primeraResena = @{ '@Autor' = $autor; '@Contenido' = $contenido; '@Puntos' = 6; '@Texto' = 'Reseña antes del fallo' }
    $segundaResena = @{ '@Autor' = $otro; '@Contenido' = $contenido; '@Puntos' = 10; '@Texto' = 'Reseña que falla' }
    Ejecutar $insertar $primeraResena
    $idResena = Escalar $buscarResena @{ '@Autor' = $autor; '@Contenido' = $contenido }
    $snapshot = Escalar $datosResenas
    $audit = Escalar $datosBitacora

    Ejecutar @"
CREATE TRIGGER dbo.TR_PruebaFalloPromedio ON dbo.Contenido AFTER UPDATE AS
BEGIN
    IF UPDATE(PromedioCalificacion) AND EXISTS (SELECT 1 FROM inserted WHERE IdContenido=$contenido)
        THROW 51999, 'Fallo de prueba al guardar el promedio.', 1;
END;
"@
    try {
        Assert-ErrorSql 51999 { Ejecutar $insertar $segundaResena } 'falla de agregado tras insertar'
        Assert-ErrorSql 51999 {
            Ejecutar $editar @{ '@Autor' = $autor; '@Resena' = $idResena; '@Puntos' = 2; '@Texto' = 'Cambio que falla' }
        } 'falla de agregado tras editar'
    }
    finally {
        Ejecutar 'DROP TRIGGER dbo.TR_PruebaFalloPromedio;'
    }
    Assert-Igual $snapshot (Escalar $datosResenas) 'fallo revierte ambas escrituras de reseñas'
    Assert-Igual $audit (Escalar $datosBitacora) 'fallo revierte bitácora'
    Assert-Igual ([decimal]6) (Escalar $promedio @{ '@Contenido' = $contenido }) 'fallo revierte promedio'
    Write-Host 'PASS reversión completa de alta y edición ante fallo del agregado.'

    Ejecutar 'UPDATE dbo.Usuario SET EstadoActivo=0 WHERE IdUsuario=@Autor' @{ '@Autor' = $otro }
    Assert-ErrorSql 51012 { Ejecutar $insertar $segundaResena } 'SQL también rechaza usuario inactivo'
    Ejecutar 'UPDATE dbo.Usuario SET EstadoActivo=1 WHERE IdUsuario=@Autor' @{ '@Autor' = $otro }

    $idCarrera = Crear-Contenido 'Carrera duplicada'
    $a = @{ '@Autor' = $autor; '@Contenido' = $idCarrera; '@Puntos' = 2; '@Texto' = 'Ganador de alta' }
    $b = @{ '@Autor' = $autor; '@Contenido' = $idCarrera; '@Puntos' = 10; '@Texto' = 'Duplicado concurrente' }
    Probar-Carrera $insertar $a $insertar $b 51010
    Assert-Igual 1 (Escalar $filas @{ '@Contenido' = $idCarrera }) 'carrera duplicada conserva una sola fila'
    Assert-Igual 2 (Escalar 'SELECT Calificacion FROM dbo.Resena WHERE IdContenido=@Contenido' @{ '@Contenido' = $idCarrera }) 'carrera duplicada conserva el voto original'
    Assert-Igual ([decimal]2) (Escalar $promedio @{ '@Contenido' = $idCarrera }) 'promedio se mantiene tras duplicado concurrente'

    $idCarrera = Crear-Contenido 'Carrera de ediciones'
    $a = @{ '@Autor' = $autor; '@Contenido' = $idCarrera; '@Puntos' = 4; '@Texto' = 'Primer voto base' }
    $b = @{ '@Autor' = $otro; '@Contenido' = $idCarrera; '@Puntos' = 8; '@Texto' = 'Segundo voto base' }
    Ejecutar $insertar $a
    Ejecutar $insertar $b
    $idPrimera = Escalar $buscarResena @{ '@Autor' = $autor; '@Contenido' = $idCarrera }
    $idSegunda = Escalar $buscarResena @{ '@Autor' = $otro; '@Contenido' = $idCarrera }
    $a = @{ '@Autor' = $autor; '@Resena' = $idPrimera; '@Puntos' = 3; '@Texto' = 'Primera edición simultánea' }
    $b = @{ '@Autor' = $otro; '@Resena' = $idSegunda; '@Puntos' = 10; '@Texto' = 'Segunda edición simultánea' }
    Probar-Carrera $editar $a $editar $b 0
    Assert-Igual 2 (Escalar $filas @{ '@Contenido' = $idCarrera }) 'carrera de ediciones conserva ambas reseñas'
    $puntuaciones = Escalar 'SELECT COUNT(*) FROM dbo.Resena WHERE (IdResena=@Primera AND Calificacion=3) OR (IdResena=@Segunda AND Calificacion=10)' @{
        '@Primera' = $idPrimera; '@Segunda' = $idSegunda
    }
    Assert-Igual 2 $puntuaciones 'carrera de ediciones conserva ambos cambios'
    Assert-Igual ([decimal]6.5) (Escalar $promedio @{ '@Contenido' = $idCarrera }) 'promedio final incluye ambas ediciones'
    Write-Host 'PASS dos carreras SQL con bloqueo verificado, filas y promedio final.'
}
