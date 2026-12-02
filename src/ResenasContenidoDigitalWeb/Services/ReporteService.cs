using System.Data;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Services;

public class ReporteService(IDataAccess dataAccess) : IReporteService
{
    public Task<DataTable> ConsultarUsuariosMasActivosAsync() =>
        dataAccess.ExecuteQueryAsync("""
            SELECT NombreUsuario, TotalResenas
            FROM dbo.VW_UsuariosMasActivos
            ORDER BY TotalResenas DESC, IdUsuario
            """);

    public Task<DataTable> ConsultarContenidosMejorCalificadosAsync() =>
        dataAccess.ExecuteQueryAsync("""
            SELECT IdContenido, Titulo, NombreTipoContenido, NombreClasificacion, PromedioCalificacion
            FROM dbo.VW_ContenidosMejorCalificados
            ORDER BY PromedioCalificacion DESC, IdContenido
            """);

    public Task<DataTable> ConsultarCantidadResenasPorContenidoAsync() =>
        dataAccess.ExecuteQueryAsync("""
            SELECT IdContenido, Titulo, NombreTipoContenido, TotalResenas
            FROM dbo.VW_CantidadResenasPorContenido
            ORDER BY TotalResenas DESC, IdContenido
            """);

    public Task<DataTable> ConsultarContenidosPorGeneroAsync() =>
        dataAccess.ExecuteQueryAsync("""
            SELECT IdContenido, Titulo, NombreGenero, NombreTipoContenido
            FROM dbo.VW_ContenidosPorGenero
            ORDER BY NombreGenero, Titulo, IdContenido
            """);
}
