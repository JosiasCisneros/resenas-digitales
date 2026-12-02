SET NOCOUNT ON;
SET XACT_ABORT ON;

-- La transacción es administrada por el script PowerShell.
IF @@TRANCOUNT = 0 OR DB_NAME() NOT LIKE N'ResenasDigitales[_]Demo%'
    THROW 51202, 'Se requiere una transacción en la base aislada de demo.', 1;

DECLARE @RolUsuario int = (SELECT IdRol FROM dbo.Rol WHERE NombreRol = 'Usuario');
IF @RolUsuario IS NULL
    THROW 51203, 'La base de demo no tiene el rol Usuario.', 1;

INSERT dbo.TipoContenido (NombreTipoContenido, Descripcion)
SELECT t.NombreTipoContenido, t.Descripcion FROM BD_ResenasContenidoDigital.dbo.TipoContenido t
WHERE NOT EXISTS (SELECT 1 FROM dbo.TipoContenido d WHERE d.NombreTipoContenido = t.NombreTipoContenido);
DECLARE @TiposNuevos int = @@ROWCOUNT;

INSERT dbo.ClasificacionEdad (NombreClasificacion, Descripcion)
SELECT c.NombreClasificacion, c.Descripcion FROM BD_ResenasContenidoDigital.dbo.ClasificacionEdad c
WHERE NOT EXISTS (SELECT 1 FROM dbo.ClasificacionEdad d WHERE d.NombreClasificacion = c.NombreClasificacion);
DECLARE @ClasificacionesNuevas int = @@ROWCOUNT;

INSERT dbo.Genero (NombreGenero, Descripcion)
SELECT g.NombreGenero, g.Descripcion FROM BD_ResenasContenidoDigital.dbo.Genero g
WHERE NOT EXISTS (SELECT 1 FROM dbo.Genero d WHERE d.NombreGenero = g.NombreGenero);
DECLARE @GenerosNuevos int = @@ROWCOUNT;

DECLARE @Autores TABLE (IdOrigen int PRIMARY KEY, IdDestino int NOT NULL UNIQUE);
MERGE dbo.Usuario AS d
USING #AutoresAcademicos AS a ON 1 = 0
WHEN NOT MATCHED THEN INSERT (NombreUsuario, CorreoElectronico, ContrasenaHash, IdRol, EstadoActivo)
    VALUES (CONCAT(N'Autor académico ', a.Numero), CONCAT(N'autor-academico-', a.Numero, N'@example.test'), a.Hash, @RolUsuario, 0)
OUTPUT a.IdOrigen, inserted.IdUsuario INTO @Autores (IdOrigen, IdDestino);

DECLARE @Contenidos TABLE (IdOrigen int PRIMARY KEY, IdDestino int NOT NULL UNIQUE);
MERGE dbo.Contenido AS d
USING (
    SELECT c.IdContenido, c.Titulo, c.Descripcion, c.FechaLanzamiento, c.DuracionMinutos, c.EstadoActivo,
           t.IdTipoContenido, ce.IdClasificacion
    FROM BD_ResenasContenidoDigital.dbo.Contenido c
    JOIN BD_ResenasContenidoDigital.dbo.TipoContenido to_ ON c.IdTipoContenido = to_.IdTipoContenido
    JOIN dbo.TipoContenido t ON t.NombreTipoContenido = to_.NombreTipoContenido
    JOIN BD_ResenasContenidoDigital.dbo.ClasificacionEdad co ON c.IdClasificacion = co.IdClasificacion
    JOIN dbo.ClasificacionEdad ce ON ce.NombreClasificacion = co.NombreClasificacion
) AS a ON 1 = 0
WHEN NOT MATCHED THEN INSERT (Titulo, Descripcion, FechaLanzamiento, DuracionMinutos, EstadoActivo, IdTipoContenido, IdClasificacion)
    VALUES (a.Titulo, a.Descripcion, a.FechaLanzamiento, a.DuracionMinutos, a.EstadoActivo, a.IdTipoContenido, a.IdClasificacion)
OUTPUT a.IdContenido, inserted.IdContenido INTO @Contenidos (IdOrigen, IdDestino);

INSERT dbo.ContenidoGenero (IdContenido, IdGenero)
SELECT c.IdDestino, g.IdGenero
FROM BD_ResenasContenidoDigital.dbo.ContenidoGenero cg
JOIN @Contenidos c ON c.IdOrigen = cg.IdContenido
JOIN BD_ResenasContenidoDigital.dbo.Genero go_ ON go_.IdGenero = cg.IdGenero
JOIN dbo.Genero g ON g.NombreGenero = go_.NombreGenero;
DECLARE @Asociaciones int = @@ROWCOUNT;

INSERT dbo.Resena (IdUsuario, IdContenido, Calificacion, Comentario, FechaResena, EstadoVisible)
SELECT u.IdDestino, c.IdDestino, r.Calificacion, r.Comentario, r.FechaResena, r.EstadoVisible
FROM BD_ResenasContenidoDigital.dbo.Resena r
JOIN @Autores u ON u.IdOrigen = r.IdUsuario
JOIN @Contenidos c ON c.IdOrigen = r.IdContenido;
DECLARE @Resenas int = @@ROWCOUNT;

IF @Asociaciones <> (SELECT COUNT(*) FROM BD_ResenasContenidoDigital.dbo.ContenidoGenero)
    OR @Resenas <> (SELECT COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Resena)
    OR (SELECT COUNT(*) FROM @Contenidos) <> (SELECT COUNT(*) FROM BD_ResenasContenidoDigital.dbo.Contenido)
    OR (SELECT COUNT(*) FROM @Autores) <> (SELECT COUNT(DISTINCT IdUsuario) FROM BD_ResenasContenidoDigital.dbo.Resena)
    THROW 51204, 'Las cantidades importadas no coinciden con el origen.', 1;

DECLARE @IdContenido int = (SELECT MIN(IdDestino) FROM @Contenidos);
WHILE @IdContenido IS NOT NULL
BEGIN
    EXEC dbo.sp_ActualizarPromedioContenido @IdContenido;
    SELECT @IdContenido = MIN(IdDestino) FROM @Contenidos WHERE IdDestino > @IdContenido;
END;

DECLARE @Fecha nvarchar(30) = CONVERT(nvarchar(30), SYSUTCDATETIME(), 126);
EXEC sys.sp_addextendedproperty @name = N'ResenasDigitales.ImportacionAcademica', @value = @Fecha;

SELECT @TiposNuevos AS TiposNuevos, @ClasificacionesNuevas AS ClasificacionesNuevas,
       @GenerosNuevos AS GenerosNuevos, (SELECT COUNT(*) FROM @Contenidos) AS Contenidos,
       @Asociaciones AS Asociaciones, @Resenas AS Resenas, (SELECT COUNT(*) FROM @Autores) AS Autores;
