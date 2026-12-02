using ResenasContenidoDigitalWeb.Models;

namespace ResenasContenidoDigitalWeb.Services.Interfaces;

public interface IListaPersonalService
{
    Task<IReadOnlyList<ListaPersonal>> ConsultarPropiasAsync(int idUsuario);
    Task<DetalleLista?> ConsultarDetalleAsync(int idUsuario, int idLista);
    Task<IReadOnlyList<OpcionCatalogo>> ConsultarDisponiblesAsync(int idUsuario, int idLista);
    Task<int> CrearAsync(int idUsuario, string nombre);
    Task<bool> RenombrarAsync(int idUsuario, int idLista, string nombre);
    Task<bool> EliminarAsync(int idUsuario, int idLista);
    Task AgregarAsync(int idUsuario, int idLista, int idContenido);
    Task<bool> QuitarAsync(int idUsuario, int idLista, int idDetalle);
}
