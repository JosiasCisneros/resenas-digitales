using System.Data;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Services;

public class BitacoraService(IDataAccess dataAccess) : IBitacoraService
{
    public Task<DataTable> ConsultarBitacoraResenaAsync() =>
        dataAccess.ExecuteQueryAsync("""
            SELECT IdResena, Accion, FechaAccion, UsuarioSistema, ValorAnterior, ValorNuevo
            FROM dbo.BitacoraResena ORDER BY FechaAccion DESC, IdBitacoraResena DESC
            """);

    public Task<DataTable> ConsultarBitacoraContenidoAsync() =>
        dataAccess.ExecuteQueryAsync("""
            SELECT IdContenido, Accion, FechaAccion, UsuarioSistema, ValorAnterior, ValorNuevo
            FROM dbo.BitacoraContenido ORDER BY FechaAccion DESC, IdBitacoraContenido DESC
            """);
}
