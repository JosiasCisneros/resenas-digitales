namespace ResenasContenidoDigitalWeb.Models;

public sealed record OpcionCatalogo(int Id, string Nombre);
public sealed record OpcionesCatalogo(
    IReadOnlyList<OpcionCatalogo> Tipos,
    IReadOnlyList<OpcionCatalogo> Clasificaciones,
    IReadOnlyList<OpcionCatalogo> Generos);

public sealed record ContenidoPublico(
    int IdContenido, string Titulo, string Descripcion, DateTime FechaLanzamiento,
    int? DuracionMinutos, string Tipo, string Clasificacion, string Generos, decimal Promedio);

public sealed record ResenaPublica(string Autor, int Calificacion, string Comentario, DateTime Fecha);
public sealed record FichaContenido(ContenidoPublico Contenido, IReadOnlyList<ResenaPublica> Resenas);

public sealed record ContenidoAdministrable(int IdContenido, string Titulo, bool Activo);
public sealed record ResenaModerable(int IdResena, string Titulo, string Autor, int Calificacion, string Comentario, bool Visible, bool ContenidoActivo);
public sealed record UsuarioAdministrable(int IdUsuario, string Nombre, string Correo, bool Activo);
