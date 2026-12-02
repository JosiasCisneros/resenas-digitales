-- Índice para el catálogo público. La primera columna fija el estado y las
-- siguientes coinciden con el orden estable de sus páginas.
CREATE INDEX IX_Contenido_Estado_Titulo_Id ON dbo.Contenido (EstadoActivo, Titulo, IdContenido);

-- Listas propias ordenadas por nombre e identificador sin leer listas ajenas.
CREATE INDEX IX_ListaPersonal_Usuario_Nombre_Id ON dbo.ListaPersonal (IdUsuario, NombreLista, IdLista)
    INCLUDE (EstadoActiva);
GO
