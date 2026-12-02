CREATE PROCEDURE [dbo].[sp_ActualizarPromedioContenido]
    @IdContenido INT
AS
BEGIN
    SET NOCOUNT ON;

    -- Validar contenido
    IF NOT EXISTS (SELECT 1 FROM dbo.Contenido WHERE IdContenido = @IdContenido)
    BEGIN
        RAISERROR('El contenido no existe.',16,1);
        RETURN;
    END

    UPDATE dbo.Contenido
    SET PromedioCalificacion =
    ISNULL
    (
        (
            SELECT CAST(AVG(CAST(Calificacion AS DECIMAL(10,2))) AS DECIMAL(10,2))
            FROM dbo.Resena
            WHERE IdContenido = @IdContenido
              AND EstadoVisible = 1
        ),
        0
    )
    WHERE IdContenido = @IdContenido;

END;
GO

CREATE PROCEDURE sp_ConsultarResenasPorContenido
    @IdContenido INT
AS
BEGIN
    SET NOCOUNT ON;

    -- Validar contenido
    IF NOT EXISTS (SELECT 1 FROM dbo.Contenido WHERE IdContenido = @IdContenido)
    BEGIN
        RAISERROR('El contenido no existe.',16,1);
        RETURN;
    END

    SELECT
        r.IdResena,
        u.NombreUsuario,
        c.Titulo,
        r.Calificacion,
        r.Comentario,
        r.FechaResena,
        r.EstadoVisible
    FROM dbo.Resena r
    INNER JOIN dbo.Usuario u
        ON r.IdUsuario = u.IdUsuario
    INNER JOIN dbo.Contenido c
        ON r.IdContenido = c.IdContenido
    WHERE r.IdContenido = @IdContenido
    ORDER BY r.FechaResena DESC;

END;
GO

CREATE PROCEDURE [dbo].[sp_InsertContenido]
    @Titulo VARCHAR(150),
    @Descripcion VARCHAR(500),
    @FechaLanzamiento DATE,
    @DuracionMinutos INT,
    @IdTipoContenido INT,
    @IdClasificacion INT,
    @PromedioCalificacion DECIMAL(4,2)
AS
BEGIN
    SET NOCOUNT ON;

    -- Validar duración
    IF @DuracionMinutos <= 0
    BEGIN
        RAISERROR('La duracion debe ser mayor que 0.',16,1);
        RETURN;
    END

    -- Validar promedio
    IF @PromedioCalificacion < 0 OR @PromedioCalificacion > 10
    BEGIN
        RAISERROR('El promedio de calificacion debe estar entre 0 y 10.',16,1);
        RETURN;
    END

    -- Validar tipo de contenido
    IF NOT EXISTS (SELECT 1 FROM dbo.TipoContenido WHERE IdTipoContenido = @IdTipoContenido)
    BEGIN
        RAISERROR('El tipo de contenido no existe.',16,1);
        RETURN;
    END

    -- Validar clasificación
    IF NOT EXISTS (SELECT 1 FROM dbo.ClasificacionEdad WHERE IdClasificacion = @IdClasificacion)
    BEGIN
        RAISERROR('La clasificacion de edad no existe.',16,1);
        RETURN;
    END

    INSERT INTO Contenido
    (
        Titulo,
        Descripcion,
        FechaLanzamiento,
        DuracionMinutos,
        IdTipoContenido,
        IdClasificacion,
        PromedioCalificacion,
        EstadoActivo
    )
    VALUES
    (
        @Titulo,
        @Descripcion,
        @FechaLanzamiento,
        @DuracionMinutos,
        @IdTipoContenido,
        @IdClasificacion,
        @PromedioCalificacion,
        1
    );
END;
GO

CREATE PROCEDURE sp_InsertContenidoALista
    @IdLista INT,
    @IdContenido INT
AS
BEGIN
    SET NOCOUNT ON;

    -- Validar lista
    IF NOT EXISTS (SELECT 1 FROM dbo.ListaPersonal WHERE IdLista = @IdLista)
    BEGIN
        RAISERROR('La lista no existe.',16,1);
        RETURN;
    END

    -- Validar contenido
    IF NOT EXISTS (SELECT 1 FROM dbo.Contenido WHERE IdContenido = @IdContenido)
    BEGIN
        RAISERROR('El contenido no existe.',16,1);
        RETURN;
    END

    -- Validar que no se repita en la misma lista
    IF EXISTS
    (
        SELECT 1
        FROM dbo.ListaDetalle
        WHERE IdLista = @IdLista
          AND IdContenido = @IdContenido
    )
    BEGIN
        RAISERROR('El contenido ya existe en la lista.',16,1);
        RETURN;
    END

    INSERT INTO dbo.ListaDetalle
    (
        IdLista,
        IdContenido,
        FechaAgregado
    )
    VALUES
    (
        @IdLista,
        @IdContenido,
        GETDATE()
    );

END;
GO

CREATE PROCEDURE sp_InsertListaPersonal
    @IdUsuario INT,
    @NombreLista VARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    -- Validar usuario
    IF NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE IdUsuario = @IdUsuario)
    BEGIN
        RAISERROR('El usuario no existe.',16,1);
        RETURN;
    END

    -- Validar nombre vacío
    IF @NombreLista IS NULL OR LTRIM(RTRIM(@NombreLista)) = ''
    BEGIN
        RAISERROR('El nombre de la lista no puede estar vacio.',16,1);
        RETURN;
    END

    INSERT INTO dbo.ListaPersonal
    (
        IdUsuario,
        NombreLista,
        FechaCreacion,
        EstadoActiva
    )
    VALUES
    (
        @IdUsuario,
        @NombreLista,
        GETDATE(),
        1
    );

END;
GO

CREATE PROCEDURE [dbo].[sp_InsertResena]
    @IdUsuario INT,
    @IdContenido INT,
    @Calificacion INT,
    @Comentario VARCHAR(500)
AS
BEGIN
    SET NOCOUNT ON;

    -- Validar usuario
    IF NOT EXISTS (SELECT 1 FROM dbo.Usuario WHERE IdUsuario = @IdUsuario)
    BEGIN
        RAISERROR('El usuario no existe.',16,1);
        RETURN;
    END

    -- Validar contenido
    IF NOT EXISTS (SELECT 1 FROM dbo.Contenido WHERE IdContenido = @IdContenido)
    BEGIN
        RAISERROR('El contenido no existe.',16,1);
        RETURN;
    END

    -- Validar calificación
    IF @Calificacion < 1 OR @Calificacion > 10
    BEGIN
        RAISERROR('La calificacion debe estar entre 1 y 10.',16,1);
        RETURN;
    END

    INSERT INTO dbo.Resena
    (
        IdUsuario,
        IdContenido,
        Calificacion,
        Comentario,
        FechaResena,
        EstadoVisible
    )
    VALUES
    (
        @IdUsuario,
        @IdContenido,
        @Calificacion,
        @Comentario,
        GETDATE(),
        1
    );

    UPDATE Contenido
    SET PromedioCalificacion =
    (
        SELECT CAST(AVG(CAST(Calificacion AS DECIMAL(10,2))) AS DECIMAL(10,2))
        FROM dbo.Resena
        WHERE IdContenido = @IdContenido
          AND EstadoVisible = 1
    )
    WHERE IdContenido = @IdContenido;

END;
GO

--¿Cuáles contenidos generan más participación dentro de la plataforma?
CREATE VIEW VW_CantidadResenasPorContenido
AS
SELECT
    c.IdContenido,
    c.Titulo,
    tc.NombreTipoContenido,
    COUNT(r.IdResena) AS TotalResenas
FROM dbo.Contenido c
INNER JOIN dbo.TipoContenido tc
    ON c.IdTipoContenido = tc.IdTipoContenido
LEFT JOIN dbo.Resena r
    ON c.IdContenido = r.IdContenido
GROUP BY
    c.IdContenido,
    c.Titulo,
    tc.NombreTipoContenido;
GO

CREATE VIEW VW_ContenidosMejorCalificados
AS
SELECT
    c.IdContenido,
    c.Titulo,
    tc.NombreTipoContenido,
    ce.NombreClasificacion,
    c.PromedioCalificacion
FROM dbo.Contenido c
INNER JOIN dbo.TipoContenido tc
    ON c.IdTipoContenido = tc.IdTipoContenido
INNER JOIN dbo.ClasificacionEdad ce
    ON c.IdClasificacion = ce.IdClasificacion;
GO

--¿Qué contenidos pertenecen a cada género dentro de la plataforma?
CREATE VIEW VW_ContenidosPorGenero
AS
SELECT
    c.IdContenido,
    c.Titulo,
    g.NombreGenero,
    tc.NombreTipoContenido
FROM dbo.Contenido c
INNER JOIN dbo.ContenidoGenero cg
    ON c.IdContenido = cg.IdContenido
INNER JOIN dbo.Genero g
    ON cg.IdGenero = g.IdGenero
INNER JOIN dbo.TipoContenido tc
    ON c.IdTipoContenido = tc.IdTipoContenido;
GO

--¿Qué usuarios participan más en la plataforma mediante reseñas?
CREATE VIEW VW_UsuariosMasActivos
AS
SELECT
    u.IdUsuario,
    u.NombreUsuario,
    u.CorreoElectronico,
    COUNT(r.IdResena) AS TotalResenas
FROM dbo.Usuario u
LEFT JOIN dbo.Resena r
    ON u.IdUsuario = r.IdUsuario
GROUP BY
    u.IdUsuario,
    u.NombreUsuario,
    u.CorreoElectronico;
GO

CREATE TRIGGER [dbo].[TR_CONTENIDO_INSERT]
ON dbo.Contenido
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted WHERE DuracionMinutos <= 0)
    BEGIN
        RAISERROR('La duracion debe ser mayor que 0.',16,1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM inserted WHERE PromedioCalificacion < 0 OR PromedioCalificacion > 10)
    BEGIN
        RAISERROR('El promedio de calificacion debe estar entre 0 y 10.',16,1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    INSERT INTO BitacoraContenido
    (IdContenido, Accion, FechaAccion, UsuarioSistema, ValorAnterior, ValorNuevo)
    SELECT
        IdContenido,
        'INSERT',
        GETDATE(),
        SYSTEM_USER,
        NULL,
        Titulo
    FROM inserted;
END;
GO

--Contenido, Update y Delete
CREATE TRIGGER TR_CONTENIDO_UPDATE_DELETE
ON dbo.Contenido
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- DELETE bitacora
    INSERT INTO dbo.BitacoraContenido
    (IdContenido, Accion, FechaAccion, UsuarioSistema, ValorAnterior, ValorNuevo)
    SELECT
        IdContenido,
        'DELETE',
        GETDATE(),
        SYSTEM_USER,
        Titulo,
        NULL
    FROM deleted
    WHERE NOT EXISTS
    (
        SELECT 1
        FROM inserted
        WHERE inserted.IdContenido = deleted.IdContenido
    );

    -- UPDATE bitacora
    INSERT INTO BitacoraContenido
    (IdContenido, Accion, FechaAccion, UsuarioSistema, ValorAnterior, ValorNuevo)
    SELECT
        i.IdContenido,
        'UPDATE',
        GETDATE(),
        SYSTEM_USER,
        d.Titulo,
        i.Titulo
    FROM inserted i
    INNER JOIN deleted d
        ON i.IdContenido = d.IdContenido;

END;
GO

CREATE TRIGGER [dbo].[TR_RESENA_INSERT]
ON [dbo].[Resena]
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM inserted WHERE Calificacion < 1 OR Calificacion > 10)
    BEGIN
        RAISERROR('La calificacion debe estar entre 1 y 10.',16,1);
        ROLLBACK TRANSACTION;
        RETURN;
    END

    INSERT INTO BitacoraResena
    (IdResena, Accion, FechaAccion, UsuarioSistema, ValorAnterior, ValorNuevo)
    SELECT
        IdResena,
        'INSERT',
        GETDATE(),
        SYSTEM_USER,
        NULL,
        Comentario
    FROM inserted;

END;
GO

CREATE TRIGGER TR_RESENA_UPDATE_DELETE
ON Resena
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- DELETE bitacora
    INSERT INTO dbo.BitacoraResena
    (IdResena, Accion, FechaAccion, UsuarioSistema, ValorAnterior, ValorNuevo)
    SELECT
        IdResena,
        'DELETE',
        GETDATE(),
        SYSTEM_USER,
        Comentario,
        NULL
    FROM deleted
    WHERE NOT EXISTS
    (
        SELECT 1
        FROM inserted
        WHERE inserted.IdResena = deleted.IdResena
    );

    -- UPDATE bitacora
    INSERT INTO BitacoraResena
    (IdResena, Accion, FechaAccion, UsuarioSistema, ValorAnterior, ValorNuevo)
    SELECT
        i.IdResena,
        'UPDATE',
        GETDATE(),
        SYSTEM_USER,
        d.Comentario,
        i.Comentario
    FROM inserted i
    INNER JOIN deleted d
        ON i.IdResena = d.IdResena;

END;
GO
