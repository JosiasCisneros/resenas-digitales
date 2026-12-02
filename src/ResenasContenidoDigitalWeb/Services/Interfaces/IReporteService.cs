using System.Data;

namespace ResenasContenidoDigitalWeb.Services.Interfaces;

public interface IReporteService
{
    Task<DataTable> ConsultarUsuariosMasActivosAsync();
    Task<DataTable> ConsultarContenidosMejorCalificadosAsync();
    Task<DataTable> ConsultarCantidadResenasPorContenidoAsync();
    Task<DataTable> ConsultarContenidosPorGeneroAsync();
}
