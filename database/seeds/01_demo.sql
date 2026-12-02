INSERT INTO dbo.Rol (NombreRol, Descripcion)
VALUES ('Usuario', 'Puede publicar reseñas'), ('Administrador', 'Puede administrar el contenido');

INSERT INTO dbo.TipoContenido (NombreTipoContenido, Descripcion)
VALUES ('Anime', 'Animación japonesa'),
       ('Cortometraje', 'Obra audiovisual breve'),
       ('Documental', 'Obra audiovisual de no ficción'),
       ('Especial', 'Emisión especial'),
       ('Miniserie', 'Serie de extensión limitada'),
       ('Película', 'Largometraje'),
       ('Programa de TV', 'Programa televisivo'),
       ('Reality Show', 'Programa de telerrealidad'),
       ('Serie', 'Obra audiovisual episódica'),
       ('Videojuego', 'Obra interactiva');

INSERT INTO dbo.ClasificacionEdad (NombreClasificacion, Descripcion)
VALUES ('General', 'Para todas las edades'), ('13+', 'A partir de los 13 años'), ('18+', 'Solo adultos');

INSERT INTO dbo.Genero (NombreGenero, Descripcion)
VALUES ('Aventura', 'Historias de exploración'), ('Ciencia ficción', 'Ficción sobre ciencia y tecnología');

INSERT INTO dbo.Contenido (Titulo, Descripcion, FechaLanzamiento, DuracionMinutos, IdTipoContenido, IdClasificacion)
SELECT 'La estación de los cometas', 'Una exploradora recupera las señales de una estación orbital.', '20231015', 96,
       t.IdTipoContenido, c.IdClasificacion
FROM dbo.TipoContenido t CROSS JOIN dbo.ClasificacionEdad c
WHERE t.NombreTipoContenido = 'Película' AND c.NombreClasificacion = 'General';

INSERT INTO dbo.ContenidoGenero (IdContenido, IdGenero)
SELECT c.IdContenido, g.IdGenero
FROM dbo.Contenido c CROSS JOIN dbo.Genero g
WHERE c.Titulo = 'La estación de los cometas' AND g.NombreGenero = 'Ciencia ficción';
