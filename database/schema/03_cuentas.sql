CREATE PROCEDURE dbo.sp_InsertUsuario
    @NombreUsuario nvarchar(100),
    @CorreoElectronico nvarchar(120),
    @ContrasenaHash varchar(256),
    @NombreRol varchar(50)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IdRol int = (SELECT IdRol FROM dbo.Rol WHERE NombreRol = @NombreRol);
    IF @IdRol IS NULL
        THROW 50001, 'El rol requerido no existe.', 1;

    INSERT INTO dbo.Usuario (NombreUsuario, CorreoElectronico, ContrasenaHash, IdRol)
    SELECT @NombreUsuario, @CorreoElectronico, @ContrasenaHash, @IdRol
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.Usuario WITH (UPDLOCK, HOLDLOCK)
        WHERE CorreoElectronico = @CorreoElectronico
    );

    SELECT CAST(@@ROWCOUNT AS bit) AS Creado;
END;
GO
