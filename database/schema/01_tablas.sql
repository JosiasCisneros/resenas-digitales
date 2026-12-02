CREATE TABLE dbo.VersionBase (
    Script varchar(120) NOT NULL PRIMARY KEY,
    FechaAplicacion datetime2 NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE dbo.Rol (
    IdRol int IDENTITY PRIMARY KEY,
    NombreRol varchar(50) NOT NULL UNIQUE,
    Descripcion varchar(150) NOT NULL
);

CREATE TABLE dbo.Usuario (
    IdUsuario int IDENTITY PRIMARY KEY,
    NombreUsuario nvarchar(100) NOT NULL,
    CorreoElectronico nvarchar(120) COLLATE Latin1_General_100_CI_AS NOT NULL UNIQUE,
    FechaRegistro datetime NOT NULL DEFAULT GETDATE(),
    EstadoActivo bit NOT NULL DEFAULT 1,
    IdRol int NOT NULL REFERENCES dbo.Rol(IdRol),
    ContrasenaHash varchar(256) NOT NULL
);

CREATE TABLE dbo.TipoContenido (
    IdTipoContenido int IDENTITY PRIMARY KEY,
    NombreTipoContenido varchar(50) NOT NULL UNIQUE,
    Descripcion varchar(150) NOT NULL
);

CREATE TABLE dbo.ClasificacionEdad (
    IdClasificacion int IDENTITY PRIMARY KEY,
    NombreClasificacion varchar(20) NOT NULL UNIQUE,
    Descripcion varchar(150) NOT NULL
);

CREATE TABLE dbo.Genero (
    IdGenero int IDENTITY PRIMARY KEY,
    NombreGenero varchar(60) NOT NULL UNIQUE,
    Descripcion varchar(150) NOT NULL
);

CREATE TABLE dbo.Contenido (
    IdContenido int IDENTITY PRIMARY KEY,
    Titulo varchar(150) NOT NULL,
    Descripcion varchar(500) NOT NULL,
    FechaLanzamiento date NOT NULL,
    DuracionMinutos int NOT NULL CHECK (DuracionMinutos > 0),
    IdTipoContenido int NOT NULL REFERENCES dbo.TipoContenido(IdTipoContenido),
    IdClasificacion int NOT NULL REFERENCES dbo.ClasificacionEdad(IdClasificacion),
    PromedioCalificacion decimal(10,2) NOT NULL DEFAULT 0 CHECK (PromedioCalificacion BETWEEN 0 AND 10),
    EstadoActivo bit NOT NULL DEFAULT 1
);

CREATE TABLE dbo.ContenidoGenero (
    IdContenidoGenero int IDENTITY PRIMARY KEY,
    IdContenido int NOT NULL REFERENCES dbo.Contenido(IdContenido) ON DELETE CASCADE,
    IdGenero int NOT NULL REFERENCES dbo.Genero(IdGenero),
    UNIQUE (IdContenido, IdGenero)
);

CREATE TABLE dbo.Resena (
    IdResena int IDENTITY PRIMARY KEY,
    IdUsuario int NOT NULL REFERENCES dbo.Usuario(IdUsuario),
    IdContenido int NOT NULL REFERENCES dbo.Contenido(IdContenido) ON DELETE CASCADE,
    Calificacion int NOT NULL CHECK (Calificacion BETWEEN 0 AND 10),
    Comentario varchar(500) NOT NULL,
    FechaResena datetime NOT NULL DEFAULT GETDATE(),
    EstadoVisible bit NOT NULL DEFAULT 1
);

CREATE TABLE dbo.ListaPersonal (
    IdLista int IDENTITY PRIMARY KEY,
    IdUsuario int NOT NULL REFERENCES dbo.Usuario(IdUsuario) ON DELETE CASCADE,
    NombreLista varchar(100) NOT NULL,
    FechaCreacion datetime NOT NULL DEFAULT GETDATE(),
    EstadoActiva bit NOT NULL DEFAULT 1
);

CREATE TABLE dbo.ListaDetalle (
    IdListaDetalle int IDENTITY PRIMARY KEY,
    IdLista int NOT NULL REFERENCES dbo.ListaPersonal(IdLista) ON DELETE CASCADE,
    IdContenido int NOT NULL REFERENCES dbo.Contenido(IdContenido) ON DELETE CASCADE,
    FechaAgregado datetime NOT NULL DEFAULT GETDATE(),
    UNIQUE (IdLista, IdContenido)
);

CREATE TABLE dbo.BitacoraResena (
    IdBitacoraResena int IDENTITY PRIMARY KEY,
    IdResena int NOT NULL,
    Accion varchar(20) NOT NULL CHECK (Accion IN ('INSERT', 'UPDATE', 'DELETE')),
    FechaAccion datetime NOT NULL DEFAULT GETDATE(),
    UsuarioSistema varchar(100) NOT NULL DEFAULT SUSER_SNAME(),
    ValorAnterior varchar(max) NULL,
    ValorNuevo varchar(max) NULL
);

CREATE TABLE dbo.BitacoraContenido (
    IdBitacoraContenido int IDENTITY PRIMARY KEY,
    IdContenido int NOT NULL,
    Accion varchar(20) NOT NULL CHECK (Accion IN ('INSERT', 'UPDATE', 'DELETE')),
    FechaAccion datetime NOT NULL DEFAULT GETDATE(),
    UsuarioSistema varchar(100) NOT NULL DEFAULT SUSER_SNAME(),
    ValorAnterior varchar(max) NULL,
    ValorNuevo varchar(max) NULL
);
