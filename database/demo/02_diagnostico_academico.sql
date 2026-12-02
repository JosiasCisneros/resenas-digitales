SET NOCOUNT ON;

DECLARE @Blancos nvarchar(6) = NCHAR(9) + NCHAR(10) + NCHAR(11) + NCHAR(12) + NCHAR(13) + NCHAR(160);

SELECT CAST(0 AS bit) AS Incompatibilidad, 'Tipos' AS Revision, COUNT(*) AS Cantidad FROM BD_ResenasContenidoDigital.dbo.TipoContenido
UNION ALL SELECT 0, 'Clasificaciones', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.ClasificacionEdad
UNION ALL SELECT 0, 'Géneros', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Genero
UNION ALL SELECT 0, 'Contenidos', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Contenido
UNION ALL SELECT 0, 'Asociaciones de género', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.ContenidoGenero
UNION ALL SELECT 0, 'Reseñas', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Resena
UNION ALL SELECT 0, 'Autores históricos', COUNT(DISTINCT IdUsuario) FROM BD_ResenasContenidoDigital.dbo.Resena
UNION ALL SELECT 1, 'Autores históricos con alias reservado ocupado', COUNT(*)
    FROM dbo.Usuario
    WHERE CorreoElectronico IN (
        SELECT CONCAT(N'autor-academico-', ROW_NUMBER() OVER (ORDER BY IdUsuario), N'@example.test')
        FROM BD_ResenasContenidoDigital.dbo.Resena GROUP BY IdUsuario
    )
UNION ALL SELECT 1, 'Parejas de reseña duplicadas', COUNT(*) FROM (
    SELECT IdUsuario, IdContenido FROM BD_ResenasContenidoDigital.dbo.Resena
    GROUP BY IdUsuario, IdContenido HAVING COUNT(*) > 1
) d
UNION ALL SELECT 1, 'Puntuaciones fuera de 1 a 10', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Resena
    WHERE Calificacion IS NULL OR Calificacion NOT BETWEEN 1 AND 10
UNION ALL SELECT 1, 'Reseñas con referencias ausentes', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Resena r
    LEFT JOIN BD_ResenasContenidoDigital.dbo.Usuario u ON u.IdUsuario = r.IdUsuario
    LEFT JOIN BD_ResenasContenidoDigital.dbo.Contenido c ON c.IdContenido = r.IdContenido
    WHERE u.IdUsuario IS NULL OR c.IdContenido IS NULL
UNION ALL SELECT 1, 'Contenidos con referencias ausentes', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Contenido c
    LEFT JOIN BD_ResenasContenidoDigital.dbo.TipoContenido t ON t.IdTipoContenido = c.IdTipoContenido
    LEFT JOIN BD_ResenasContenidoDigital.dbo.ClasificacionEdad ce ON ce.IdClasificacion = c.IdClasificacion
    WHERE t.IdTipoContenido IS NULL OR ce.IdClasificacion IS NULL
UNION ALL SELECT 1, 'Asociaciones de género con referencias ausentes', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.ContenidoGenero cg
    LEFT JOIN BD_ResenasContenidoDigital.dbo.Contenido c ON c.IdContenido = cg.IdContenido
    LEFT JOIN BD_ResenasContenidoDigital.dbo.Genero g ON g.IdGenero = cg.IdGenero
    WHERE c.IdContenido IS NULL OR g.IdGenero IS NULL
UNION ALL SELECT 1, 'Parejas de contenido y género duplicadas', COUNT(*) FROM (
    SELECT IdContenido, IdGenero FROM BD_ResenasContenidoDigital.dbo.ContenidoGenero
    GROUP BY IdContenido, IdGenero HAVING COUNT(*) > 1
) d
UNION ALL SELECT 1, 'Contenidos con datos incompatibles', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Contenido
    WHERE NULLIF(TRIM(TRANSLATE(CONVERT(nvarchar(150), Titulo), @Blancos, N'      ')), N'') IS NULL
       OR DATALENGTH(Titulo) > 150
       OR NULLIF(TRIM(TRANSLATE(CONVERT(nvarchar(500), Descripcion), @Blancos, N'      ')), N'') IS NULL
       OR DATALENGTH(Descripcion) > 500 OR DuracionMinutos <= 0 OR FechaLanzamiento IS NULL OR EstadoActivo IS NULL
UNION ALL SELECT 1, 'Reseñas con comentario, fecha o visibilidad incompatibles', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Resena
    WHERE NULLIF(TRIM(TRANSLATE(CONVERT(nvarchar(max), Comentario), @Blancos, N'      ')), N'') IS NULL
       OR DATALENGTH(CONVERT(nvarchar(max), Comentario)) > 1000 OR FechaResena IS NULL OR EstadoVisible IS NULL
UNION ALL SELECT 1, 'Tipos incompatibles', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.TipoContenido
    WHERE NULLIF(TRIM(TRANSLATE(CONVERT(nvarchar(50), NombreTipoContenido), @Blancos, N'      ')), N'') IS NULL
       OR DATALENGTH(NombreTipoContenido) > 50 OR Descripcion IS NULL OR DATALENGTH(Descripcion) > 150
UNION ALL SELECT 1, 'Clasificaciones incompatibles', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.ClasificacionEdad
    WHERE NULLIF(TRIM(TRANSLATE(CONVERT(nvarchar(20), NombreClasificacion), @Blancos, N'      ')), N'') IS NULL
       OR DATALENGTH(NombreClasificacion) > 20 OR Descripcion IS NULL OR DATALENGTH(Descripcion) > 150
UNION ALL SELECT 1, 'Géneros incompatibles', COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Genero
    WHERE NULLIF(TRIM(TRANSLATE(CONVERT(nvarchar(60), NombreGenero), @Blancos, N'      ')), N'') IS NULL
       OR DATALENGTH(NombreGenero) > 60 OR Descripcion IS NULL OR DATALENGTH(Descripcion) > 150;
