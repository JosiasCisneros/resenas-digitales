using System.Data;

namespace ResenasContenidoDigitalWeb.Services.Interfaces;

public interface IBitacoraService
{
    Task<DataTable> ConsultarBitacoraResenaAsync();
    Task<DataTable> ConsultarBitacoraContenidoAsync();
}
