SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @Bloqueo int;
    EXEC @Bloqueo = sys.sp_getapplock @Resource = N'ResenasDigitales.Ejemplos',
        @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 5000;
    IF @Bloqueo < 0
        THROW 51200, 'Hay otra carga de ejemplos en curso.', 1;

    DECLARE @Autor int = (
        SELECT u.IdUsuario FROM dbo.Usuario u JOIN dbo.Rol r ON r.IdRol = u.IdRol
        WHERE u.CorreoElectronico = @Correo AND u.EstadoActivo = 1 AND r.NombreRol = 'Usuario'
    );
    IF @Autor IS NULL
        THROW 51201, 'El correo debe corresponder a una cuenta activa con rol Usuario.', 1;

    DECLARE @Anime int = (SELECT IdTipoContenido FROM dbo.TipoContenido WHERE NombreTipoContenido = 'Anime');
    DECLARE @Videojuego int = (SELECT IdTipoContenido FROM dbo.TipoContenido WHERE NombreTipoContenido = 'Videojuego');
    DECLARE @General int = (SELECT IdClasificacion FROM dbo.ClasificacionEdad WHERE NombreClasificacion = 'General');
    DECLARE @Generos dbo.GenerosContenido;
    INSERT @Generos (IdGenero) SELECT IdGenero FROM dbo.Genero WHERE NombreGenero = 'Aventura';

    IF NOT EXISTS (SELECT 1 FROM dbo.Contenido WHERE Titulo = 'Ejemplo: Brújula de papel')
        EXEC dbo.sp_GuardarContenido NULL, 'Ejemplo: Brújula de papel', 'Una joven cartógrafa dibuja rutas imposibles.',
            '20250302', 24, @Anime, @General, @Generos;

    IF NOT EXISTS (SELECT 1 FROM dbo.Contenido WHERE Titulo = 'Ejemplo: Jardín de órbitas')
        EXEC dbo.sp_GuardarContenido NULL, 'Ejemplo: Jardín de órbitas', 'Un juego de exploración en islas orbitales.',
            '20250814', NULL, @Videojuego, @General, @Generos;

    DECLARE @Contenido int = (
        SELECT MIN(IdContenido) FROM dbo.Contenido WHERE Titulo = 'Ejemplo: Brújula de papel' AND EstadoActivo = 1
    );
    IF @Contenido IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM dbo.Resena WHERE IdUsuario = @Autor AND IdContenido = @Contenido
    )
        EXEC dbo.sp_InsertResena @Autor, @Contenido, 8, N'La exploración y el estilo de animación sostienen bien el episodio.';

    IF @Contenido IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM dbo.ListaPersonal WHERE IdUsuario = @Autor AND NombreLista = N'Ejemplo: Mi próxima función'
    )
    BEGIN
        DECLARE @Nueva TABLE (IdLista int);
        INSERT @Nueva EXEC dbo.sp_InsertListaPersonal @Autor, N'Ejemplo: Mi próxima función';
        DECLARE @Lista int = (SELECT IdLista FROM @Nueva);
        EXEC dbo.sp_InsertContenidoALista @Lista, @Contenido, @Autor;
    END;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
