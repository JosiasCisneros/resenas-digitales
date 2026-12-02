-- El preparador ejecuta todos los lotes y el registro de versión en una transacción.
IF EXISTS (SELECT 1 FROM dbo.Resena GROUP BY IdUsuario, IdContenido HAVING COUNT(*) > 1)
    THROW 51000, 'Hay reseñas duplicadas por usuario y contenido. Resuelve los duplicados antes de migrar.', 1;

IF EXISTS (SELECT 1 FROM dbo.Resena WHERE Calificacion NOT BETWEEN 1 AND 10)
    THROW 51001, 'Hay reseñas con calificación fuera de 1 a 10. Corrige esos datos antes de migrar.', 1;

DECLARE @CheckAnterior sysname = (
    SELECT name FROM sys.check_constraints
    WHERE parent_object_id = OBJECT_ID(N'dbo.Resena')
      AND parent_column_id = COLUMNPROPERTY(OBJECT_ID(N'dbo.Resena'), 'Calificacion', 'ColumnId')
      AND is_system_named = 1
);
IF @CheckAnterior IS NULL
    THROW 51002, 'No se encontró la restricción de calificación esperada de la entrega 01.', 1;

DECLARE @EliminarCheck nvarchar(256) = N'ALTER TABLE dbo.Resena DROP CONSTRAINT ' + QUOTENAME(@CheckAnterior);
EXEC sys.sp_executesql @EliminarCheck;
ALTER TABLE dbo.Resena ADD CONSTRAINT CK_Resena_Calificacion CHECK (Calificacion BETWEEN 1 AND 10);
ALTER TABLE dbo.Resena ADD CONSTRAINT UQ_Resena_UsuarioContenido UNIQUE (IdUsuario, IdContenido);
ALTER TABLE dbo.Resena ALTER COLUMN Comentario nvarchar(500) NOT NULL;
ALTER TABLE dbo.BitacoraResena ALTER COLUMN ValorAnterior nvarchar(max) NULL;
ALTER TABLE dbo.BitacoraResena ALTER COLUMN ValorNuevo nvarchar(max) NULL;
CREATE INDEX IX_Resena_ContenidoVisible ON dbo.Resena(IdContenido, EstadoVisible)
    INCLUDE (Calificacion);
GO

CREATE OR ALTER PROCEDURE dbo.sp_ActualizarPromedioContenido
    @IdContenido int
AS
BEGIN
    SET NOCOUNT ON;

    -- El escritor debe bloquear el contenido antes de cambiar la reseña.
    -- NULL se reserva para la reconciliación inicial en la transacción de migración.
    IF @@TRANCOUNT = 0
        THROW 51015, 'El promedio debe recalcularse dentro de la transacción de escritura.', 1;

    UPDATE c
    SET PromedioCalificacion = p.Promedio
    FROM dbo.Contenido AS c
    CROSS APPLY (
        SELECT COALESCE(AVG(CONVERT(decimal(10,2), r.Calificacion)), 0) AS Promedio
        FROM dbo.Resena AS r
        WHERE r.IdContenido = c.IdContenido AND r.EstadoVisible = 1
    ) AS p
    WHERE (@IdContenido IS NULL OR c.IdContenido = @IdContenido)
      AND c.PromedioCalificacion <> CONVERT(decimal(10,2), p.Promedio)
    OPTION (RECOMPILE);
END;
GO

-- Este procedimiento conserva el bloqueo hasta que el escritor confirma o revierte.
CREATE PROCEDURE dbo.sp_ValidarEscrituraResena
    @IdUsuario int,
    @IdContenido int,
    @Calificacion int,
    @Comentario nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;

    IF @Calificacion IS NULL OR @Calificacion NOT BETWEEN 1 AND 10 OR
       @Comentario IS NULL OR DATALENGTH(@Comentario) > 1000 OR
       LEN(TRIM(TRANSLATE(@Comentario, NCHAR(9) + NCHAR(10) + NCHAR(11) + NCHAR(12) + NCHAR(13) + NCHAR(160), N'      '))) = 0
        THROW 51013, 'La calificación debe estar entre 1 y 10 y el comentario debe tener de 1 a 500 caracteres.', 1;

    DECLARE @ContenidoActivo bit;
    SELECT @ContenidoActivo = EstadoActivo
    FROM dbo.Contenido WITH (UPDLOCK, HOLDLOCK)
    WHERE IdContenido = @IdContenido;

    IF COALESCE(@ContenidoActivo, 0) = 0
        THROW 51011, 'El contenido seleccionado no está disponible.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.Usuario WITH (HOLDLOCK) WHERE IdUsuario = @IdUsuario AND EstadoActivo = 1)
        THROW 51012, 'La cuenta no está activa.', 1;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_InsertResena
    @IdUsuario int,
    @IdContenido int,
    @Calificacion int,
    @Comentario nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

    BEGIN TRY
        BEGIN TRANSACTION;

        EXEC dbo.sp_ValidarEscrituraResena @IdUsuario, @IdContenido, @Calificacion, @Comentario;
        IF EXISTS (SELECT 1 FROM dbo.Resena WHERE IdUsuario = @IdUsuario AND IdContenido = @IdContenido)
            THROW 51010, 'Ya publicaste una reseña para este contenido.', 1;

        INSERT INTO dbo.Resena (IdUsuario, IdContenido, Calificacion, Comentario)
        VALUES (@IdUsuario, @IdContenido, @Calificacion, @Comentario);

        EXEC dbo.sp_ActualizarPromedioContenido @IdContenido;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE dbo.sp_EditarResena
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
        -- Identificar el contenido sin bloquear la reseña durante la espera por el contenido.
        SELECT @IdContenido = IdContenido
        FROM dbo.Resena
        WHERE IdResena = @IdResena AND IdUsuario = @IdUsuario;

        IF @IdContenido IS NULL
            THROW 51014, 'Reseña no encontrada.', 1;

        EXEC dbo.sp_ValidarEscrituraResena @IdUsuario, @IdContenido, @Calificacion, @Comentario;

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

CREATE OR ALTER PROCEDURE dbo.sp_InsertContenido
    @Titulo varchar(150),
    @Descripcion varchar(500),
    @FechaLanzamiento date,
    @DuracionMinutos int,
    @IdTipoContenido int,
    @IdClasificacion int
AS
BEGIN
    SET NOCOUNT ON;

    IF @DuracionMinutos <= 0
        THROW 51016, 'La duración debe ser mayor que cero.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.TipoContenido WHERE IdTipoContenido = @IdTipoContenido)
        THROW 51017, 'El tipo de contenido no existe.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.ClasificacionEdad WHERE IdClasificacion = @IdClasificacion)
        THROW 51018, 'La clasificación de edad no existe.', 1;

    INSERT INTO dbo.Contenido (Titulo, Descripcion, FechaLanzamiento, DuracionMinutos, IdTipoContenido, IdClasificacion)
    VALUES (@Titulo, @Descripcion, @FechaLanzamiento, @DuracionMinutos, @IdTipoContenido, @IdClasificacion);
END;
GO

EXEC dbo.sp_ActualizarPromedioContenido @IdContenido = NULL;
GO
