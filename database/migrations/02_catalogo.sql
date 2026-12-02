ALTER TABLE dbo.Contenido ALTER COLUMN DuracionMinutos int NULL;
GO

CREATE TYPE dbo.GenerosContenido AS TABLE (IdGenero int NOT NULL PRIMARY KEY);
GO

CREATE OR ALTER PROCEDURE dbo.sp_InsertContenido
    @Titulo varchar(150),
    @Descripcion varchar(500),
    @FechaLanzamiento date,
    @DuracionMinutos int,
    @IdTipoContenido int,
    @IdClasificacion int,
    @IdNuevo int = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    IF @DuracionMinutos <= 0
        THROW 51016, 'La duración debe ser mayor que cero.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.TipoContenido WHERE IdTipoContenido = @IdTipoContenido)
        THROW 51017, 'El tipo de contenido no existe.', 1;
    IF NOT EXISTS (SELECT 1 FROM dbo.ClasificacionEdad WHERE IdClasificacion = @IdClasificacion)
        THROW 51018, 'La clasificación de edad no existe.', 1;

    INSERT dbo.Contenido (Titulo, Descripcion, FechaLanzamiento, DuracionMinutos, IdTipoContenido, IdClasificacion)
    VALUES (@Titulo, @Descripcion, @FechaLanzamiento, @DuracionMinutos, @IdTipoContenido, @IdClasificacion);

    SET @IdNuevo = CONVERT(int, SCOPE_IDENTITY());
END;
GO

CREATE PROCEDURE dbo.sp_GuardarContenido
    @IdContenido int,
    @Titulo varchar(150),
    @Descripcion varchar(500),
    @FechaLanzamiento date,
    @DuracionMinutos int,
    @IdTipoContenido int,
    @IdClasificacion int,
    @Generos dbo.GenerosContenido READONLY
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF EXISTS (SELECT IdGenero FROM @Generos EXCEPT SELECT IdGenero FROM dbo.Genero)
            THROW 51019, 'Algún género seleccionado no existe.', 1;

        IF @IdContenido IS NULL
            EXEC dbo.sp_InsertContenido @Titulo, @Descripcion, @FechaLanzamiento,
                @DuracionMinutos, @IdTipoContenido, @IdClasificacion, @IdContenido OUTPUT;
        ELSE
        BEGIN
            UPDATE dbo.Contenido
            SET Titulo = @Titulo, Descripcion = @Descripcion, FechaLanzamiento = @FechaLanzamiento,
                DuracionMinutos = @DuracionMinutos, IdTipoContenido = @IdTipoContenido, IdClasificacion = @IdClasificacion
            WHERE IdContenido = @IdContenido;

            IF @@ROWCOUNT = 0
                THROW 51020, 'Contenido no encontrado.', 1;
        END;

        DELETE cg FROM dbo.ContenidoGenero cg
        WHERE cg.IdContenido = @IdContenido AND NOT EXISTS (SELECT 1 FROM @Generos g WHERE g.IdGenero = cg.IdGenero);

        INSERT dbo.ContenidoGenero (IdContenido, IdGenero)
        SELECT @IdContenido, g.IdGenero FROM @Generos g
        WHERE NOT EXISTS (
            SELECT 1 FROM dbo.ContenidoGenero cg WHERE cg.IdContenido = @IdContenido AND cg.IdGenero = g.IdGenero
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE dbo.sp_BloquearContenidoResena
    @IdContenido int,
    @EstadoActivo bit OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    IF @@TRANCOUNT = 0
        THROW 51015, 'El contenido se debe bloquear dentro de la transacción de escritura.', 1;

    SET @EstadoActivo = NULL;
    SELECT @EstadoActivo = EstadoActivo
    FROM dbo.Contenido WITH (UPDLOCK, HOLDLOCK)
    WHERE IdContenido = @IdContenido;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_ValidarEscrituraResena
    @IdUsuario int,
    @IdContenido int,
    @Calificacion int,
    @Comentario nvarchar(max),
    @ExigirContenidoActivo bit = 1
AS
BEGIN
    SET NOCOUNT ON;

    IF @Calificacion IS NULL OR @Calificacion NOT BETWEEN 1 AND 10 OR
       @Comentario IS NULL OR DATALENGTH(@Comentario) > 1000 OR
       LEN(TRIM(TRANSLATE(@Comentario, NCHAR(9) + NCHAR(10) + NCHAR(11) + NCHAR(12) + NCHAR(13) + NCHAR(160), N'      '))) = 0
        THROW 51013, 'La calificación debe estar entre 1 y 10 y el comentario debe tener de 1 a 500 caracteres.', 1;

    DECLARE @EstadoActivo bit;
    EXEC dbo.sp_BloquearContenidoResena @IdContenido, @EstadoActivo OUTPUT;

    IF @EstadoActivo IS NULL OR (@ExigirContenidoActivo = 1 AND @EstadoActivo = 0)
        THROW 51011, 'El contenido seleccionado no está disponible.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Usuario WITH (HOLDLOCK) WHERE IdUsuario = @IdUsuario AND EstadoActivo = 1)
        THROW 51012, 'La cuenta no está activa.', 1;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_EditarResena
    @IdUsuario int,
    @IdResena int,
    @Calificacion int,
    @Comentario nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @IdContenido int;
        SELECT @IdContenido = IdContenido
        FROM dbo.Resena
        WHERE IdResena = @IdResena AND IdUsuario = @IdUsuario;

        IF @IdContenido IS NULL
            THROW 51014, 'Reseña no encontrada.', 1;

        EXEC dbo.sp_ValidarEscrituraResena @IdUsuario, @IdContenido, @Calificacion, @Comentario, @ExigirContenidoActivo = 0;

        UPDATE dbo.Resena
        SET Calificacion = @Calificacion, Comentario = @Comentario
        WHERE IdResena = @IdResena AND IdUsuario = @IdUsuario AND IdContenido = @IdContenido;

        IF @@ROWCOUNT = 0
            THROW 51014, 'Reseña no encontrada.', 1;

        EXEC dbo.sp_ActualizarPromedioContenido @IdContenido;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE dbo.sp_ModerarResena
    @IdResena int,
    @Visible bit
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @IdContenido int, @EstadoActivo bit;
        SELECT @IdContenido = IdContenido FROM dbo.Resena WHERE IdResena = @IdResena;
        EXEC dbo.sp_BloquearContenidoResena @IdContenido, @EstadoActivo OUTPUT;

        IF @EstadoActivo IS NULL OR NOT EXISTS (
            SELECT 1 FROM dbo.Resena WHERE IdResena = @IdResena AND IdContenido = @IdContenido
        )
            THROW 51014, 'Reseña no encontrada.', 1;

        UPDATE dbo.Resena
        SET EstadoVisible = @Visible
        WHERE IdResena = @IdResena AND IdContenido = @IdContenido AND EstadoVisible <> @Visible;

        EXEC dbo.sp_ActualizarPromedioContenido @IdContenido;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_ConsultarResenasPorContenido
    @IdContenido int
AS
BEGIN
    SET NOCOUNT ON;

    SELECT r.IdResena, u.NombreUsuario, c.Titulo, r.Calificacion, r.Comentario, r.FechaResena, r.EstadoVisible
    FROM dbo.Resena r
    JOIN dbo.Usuario u ON u.IdUsuario = r.IdUsuario
    JOIN dbo.Contenido c ON c.IdContenido = r.IdContenido
    WHERE r.IdContenido = @IdContenido AND r.EstadoVisible = 1 AND c.EstadoActivo = 1
    ORDER BY r.FechaResena DESC, r.IdResena DESC;
END;
GO
