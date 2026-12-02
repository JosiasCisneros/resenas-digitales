ALTER TABLE dbo.ListaPersonal ALTER COLUMN NombreLista nvarchar(100) NOT NULL;
GO

CREATE OR ALTER PROCEDURE dbo.sp_InsertListaPersonal
    @IdUsuario int,
    @NombreLista nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;

    SET @NombreLista = TRIM(@NombreLista);
    IF @NombreLista IS NULL OR @NombreLista = N'' OR DATALENGTH(@NombreLista) > 200
        THROW 51104, 'El nombre debe tener entre 1 y 100 caracteres.', 1;

    INSERT INTO dbo.ListaPersonal (IdUsuario, NombreLista)
    VALUES (@IdUsuario, @NombreLista);

    SELECT CONVERT(int, SCOPE_IDENTITY()) AS IdLista;
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_InsertContenidoALista
    @IdLista int,
    @IdContenido int,
    @IdUsuario int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @ListaActiva bit;
        SELECT @ListaActiva = EstadoActiva
        FROM dbo.ListaPersonal WITH (UPDLOCK, HOLDLOCK)
        WHERE IdLista = @IdLista AND IdUsuario = @IdUsuario;

        IF @ListaActiva IS NULL
            THROW 51101, 'Lista no encontrada.', 1;

        IF @ListaActiva = 0
            THROW 51103, 'La lista está inactiva.', 1;

        IF NOT EXISTS (
            SELECT 1 FROM dbo.Contenido WITH (HOLDLOCK)
            WHERE IdContenido = @IdContenido AND EstadoActivo = 1
        )
            THROW 51105, 'El contenido no está disponible.', 1;

        IF EXISTS (SELECT 1 FROM dbo.ListaDetalle WHERE IdLista = @IdLista AND IdContenido = @IdContenido)
            THROW 51102, 'Este contenido ya está en la lista.', 1;

        INSERT INTO dbo.ListaDetalle (IdLista, IdContenido)
        VALUES (@IdLista, @IdContenido);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
