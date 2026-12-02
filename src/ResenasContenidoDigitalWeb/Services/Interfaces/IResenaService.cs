using System.Data;
using ResenasContenidoDigitalWeb.Models;

namespace ResenasContenidoDigitalWeb.Services.Interfaces;

public interface IResenaService
{
    Task InsertarResenaAsync(int idUsuario, int idContenido, int calificacion, string comentario);
    Task EditarResenaAsync(int idUsuario, int idResena, int calificacion, string comentario);
    Task<IReadOnlyList<ResenaPropia>> ConsultarPropiasAsync(int idUsuario);
    Task<ResenaPropia?> ConsultarPropiaAsync(int idUsuario, int idResena);
    Task<DataTable> ConsultarContenidosActivosAsync();
    Task<IReadOnlyList<ResenaModerable>> ConsultarModerablesAsync();
    Task CambiarVisibilidadAsync(int id, bool visible);
}
