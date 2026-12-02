-- Carga manual para la demo local. Detener la app antes de ejecutar.
-- Completa hasta 5 reseñas visibles por contenido (no agrega 5 en cada ejecución).
-- Requiere la importación académica y sus autores ficticios desactivados.
-- No modifica reseñas existentes, cuentas ni la base académica original.
USE [ResenasDigitales_Demo];
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() <> N'ResenasDigitales_Demo'
    THROW 51300, 'Selecciona la base ResenasDigitales_Demo.', 1;

BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @Bloqueo int;
    EXEC @Bloqueo = sys.sp_getapplock
        @Resource = N'ResenasDigitales.ResenasVisuales',
        @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 5000;
    IF @Bloqueo < 0
        THROW 51301, 'Hay otra carga de reseñas visuales en curso.', 1;

    DECLARE @Autores TABLE (IdUsuario int PRIMARY KEY);
    INSERT @Autores
    SELECT u.IdUsuario
    FROM dbo.Usuario u
    JOIN dbo.Rol r ON r.IdRol = u.IdRol
    WHERE u.EstadoActivo = 0 AND r.NombreRol = 'Usuario'
      AND u.CorreoElectronico IN (
          N'autor-academico-1@example.test', N'autor-academico-2@example.test',
          N'autor-academico-3@example.test', N'autor-academico-4@example.test',
          N'autor-academico-5@example.test', N'autor-academico-6@example.test',
          N'autor-academico-7@example.test', N'autor-academico-8@example.test',
          N'autor-academico-9@example.test', N'autor-academico-10@example.test'
      );

    DECLARE @Contenido TABLE (IdContenido int PRIMARY KEY, Faltan int NOT NULL);
    -- Mismo recurso de bloqueo que usan las escrituras normales de reseñas.
    INSERT @Contenido
    SELECT c.IdContenido, 0
    FROM dbo.Contenido c WITH (UPDLOCK, HOLDLOCK);

    UPDATE c SET Faltan = CASE WHEN v.Cantidad < 5 THEN 5 - v.Cantidad ELSE 0 END
    FROM @Contenido c
    CROSS APPLY (
        SELECT COUNT(*) AS Cantidad FROM dbo.Resena r
        WHERE r.IdContenido = c.IdContenido AND r.EstadoVisible = 1
    ) v;

    -- Una reseña oculta también ocupa su pareja autor/contenido.
    IF EXISTS (
        SELECT 1 FROM @Contenido c
        WHERE c.Faltan > (
            SELECT COUNT(*) FROM @Autores a
            WHERE NOT EXISTS (
                SELECT 1 FROM dbo.Resena r
                WHERE r.IdUsuario = a.IdUsuario AND r.IdContenido = c.IdContenido
            )
        )
    )
        THROW 51302, 'No hay suficientes autores ficticios disponibles. No se cambió ningún dato.', 1;

    DECLARE @Textos TABLE (Numero int PRIMARY KEY, Nota int NOT NULL, Comentario nvarchar(500) NOT NULL);
    INSERT @Textos VALUES
    (0, 9, N'Me gustó mucho. Tiene una identidad propia y varios momentos que se quedan en la memoria.'),
    (1, 7, N'Una propuesta interesante, aunque el ritmo no siempre me convenció. En conjunto, la disfruté.'),
    (2, 8, N'La presentación está muy cuidada y acompaña bien la experiencia. Es de esas obras que invitan a prestar atención a los pequeños detalles.'),
    (3, 5, N'Tiene buenas ideas, pero algunas se quedan a medio camino. Me habría gustado un desarrollo más consistente.'),
    (4, 10, N'Superó mis expectativas. Volvería a dedicarle tiempo y la recomendaría sin dudarlo.'),
    (5, 6, N'Cumple con lo que propone. Hay partes memorables y otras que se sienten algo repetitivas.'),
    (6, 8, N'Empecé sin saber demasiado y terminé con una buena impresión. Destaco su atmósfera y la manera en que mantiene el interés sin explicarlo todo desde el principio.'),
    (7, 4, N'No terminó de conectar conmigo. Reconozco el cuidado de algunos detalles, pero esperaba algo diferente.'),
    (8, 9, N'Una experiencia que vale la pena descubrir con calma. Su estilo y sus ideas funcionan especialmente bien juntos.'),
    (9, 7, N'Recomendable si te interesa su propuesta. No todo funciona igual de bien, pero tiene suficientes aciertos para darle una oportunidad.');

    DECLARE @Agregadas TABLE (IdContenido int NOT NULL);
    ;WITH Candidatas AS (
        SELECT c.IdContenido, c.Faltan, a.IdUsuario,
            ROW_NUMBER() OVER (PARTITION BY c.IdContenido ORDER BY a.IdUsuario) AS Posicion
        FROM @Contenido c CROSS JOIN @Autores a
        WHERE c.Faltan > 0 AND NOT EXISTS (
            SELECT 1 FROM dbo.Resena r
            WHERE r.IdContenido = c.IdContenido AND r.IdUsuario = a.IdUsuario
        )
    )
    INSERT dbo.Resena (IdUsuario, IdContenido, Calificacion, Comentario, FechaResena, EstadoVisible)
    OUTPUT inserted.IdContenido INTO @Agregadas
    SELECT c.IdUsuario, c.IdContenido, t.Nota, t.Comentario,
           DATEADD(day, -CONVERT(int, (CONVERT(bigint, c.IdContenido) + c.Posicion) % 30), GETDATE()), 1
    FROM Candidatas c
    JOIN @Textos t ON t.Numero = (CONVERT(bigint, c.IdContenido) + c.Posicion) % 10
    WHERE c.Posicion <= c.Faltan;

    DECLARE @Id int = (SELECT MIN(IdContenido) FROM @Agregadas);
    WHILE @Id IS NOT NULL
    BEGIN
        EXEC dbo.sp_ActualizarPromedioContenido @Id;
        SELECT @Id = MIN(IdContenido) FROM @Agregadas WHERE IdContenido > @Id;
    END;

    IF EXISTS (
        SELECT 1 FROM @Contenido c
        WHERE (SELECT COUNT(*) FROM dbo.Resena r
               WHERE r.IdContenido = c.IdContenido AND r.EstadoVisible = 1) < 5
    )
        THROW 51303, 'No se alcanzó el mínimo de reseñas. Se revierte la carga.', 1;

    COMMIT TRANSACTION;
    SELECT COUNT(*) AS ResenasAgregadas, COUNT(DISTINCT IdContenido) AS ContenidosCompletados
    FROM @Agregadas;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
