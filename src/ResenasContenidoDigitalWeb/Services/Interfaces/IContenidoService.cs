using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Models.ViewModels;

namespace ResenasContenidoDigitalWeb.Services.Interfaces;

public interface IContenidoService
{
    Task<OpcionesCatalogo> ConsultarOpcionesAsync();
    Task<IReadOnlyList<ContenidoPublico>> BuscarAsync(CatalogoFiltro filtro, int tamano);
    Task<FichaContenido?> ConsultarFichaAsync(int id);
    Task<IReadOnlyList<ContenidoAdministrable>> ConsultarAdministrablesAsync();
    Task<ContenidoCreateViewModel?> ConsultarEdicionAsync(int id);
    Task GuardarAsync(int? id, ContenidoCreateViewModel model);
    Task<bool> CambiarEstadoAsync(int id, bool activo);
}
