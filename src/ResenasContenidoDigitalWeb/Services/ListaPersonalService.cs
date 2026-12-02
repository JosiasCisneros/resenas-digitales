using System.Data;
using Microsoft.Data.SqlClient;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Services;

public class ListaPersonalService(IDataAccess dataAccess) : IListaPersonalService
{
    public async Task<IReadOnlyList<ListaPersonal>> ConsultarPropiasAsync(int idUsuario)
    {
        var tabla = await dataAccess.ExecuteQueryAsync("""
            SELECT IdLista, NombreLista, EstadoActiva FROM dbo.ListaPersonal
            WHERE IdUsuario = @IdUsuario
            ORDER BY NombreLista, IdLista
            """, [Usuario(idUsuario)]);

        return tabla.Rows.Cast<DataRow>().Select(MapearLista).ToList();
    }

    public async Task<DetalleLista?> ConsultarDetalleAsync(int idUsuario, int idLista)
    {
        var tabla = await dataAccess.ExecuteQueryAsync("""
            SELECT l.IdLista, l.NombreLista, l.EstadoActiva,
                   d.IdListaDetalle, c.IdContenido, c.Titulo, c.EstadoActivo
            FROM dbo.ListaPersonal l
            LEFT JOIN dbo.ListaDetalle d ON d.IdLista = l.IdLista
            LEFT JOIN dbo.Contenido c ON c.IdContenido = d.IdContenido
            WHERE l.IdLista = @IdLista AND l.IdUsuario = @IdUsuario
            ORDER BY d.FechaAgregado DESC, d.IdListaDetalle DESC
            """, [Lista(idLista), Usuario(idUsuario)]);

        if (tabla.Rows.Count == 0)
        {
            return null;
        }

        var entradas = tabla.Rows.Cast<DataRow>().Where(fila => !fila.IsNull("IdListaDetalle"))
            .Select(fila => new EntradaLista(fila.Field<int>("IdListaDetalle"), fila.Field<int>("IdContenido"),
                fila.Field<string>("Titulo")!, fila.Field<bool>("EstadoActivo"))).ToList();

        return new DetalleLista(MapearLista(tabla.Rows[0]), entradas);
    }

    public async Task<IReadOnlyList<OpcionCatalogo>> ConsultarDisponiblesAsync(int idUsuario, int idLista)
    {
        var tabla = await dataAccess.ExecuteQueryAsync("""
            SELECT c.IdContenido, c.Titulo
            FROM dbo.Contenido c
            WHERE c.EstadoActivo = 1
              AND EXISTS (
                  SELECT 1 FROM dbo.ListaPersonal l
                  WHERE l.IdLista = @IdLista AND l.IdUsuario = @IdUsuario AND l.EstadoActiva = 1
              )
              AND NOT EXISTS (
                  SELECT 1 FROM dbo.ListaDetalle d WHERE d.IdLista = @IdLista AND d.IdContenido = c.IdContenido
              )
            ORDER BY c.Titulo, c.IdContenido
            """, [Lista(idLista), Usuario(idUsuario)]);

        return tabla.Rows.Cast<DataRow>().Select(fila =>
            new OpcionCatalogo(fila.Field<int>("IdContenido"), fila.Field<string>("Titulo")!)).ToList();
    }

    public async Task<int> CrearAsync(int idUsuario, string nombre)
    {
        var tabla = await dataAccess.ExecuteStoredProcedureAsync($"dbo.{DatabaseObjects.StoredProcedures.InsertListaPersonal}",
            [Usuario(idUsuario), SqlParameterHelper.Create("@NombreLista", nombre, SqlDbType.NVarChar)]);
        return tabla.Rows[0].Field<int>("IdLista");
    }

    public Task<bool> RenombrarAsync(int idUsuario, int idLista, string nombre) =>
        AfectoFilaAsync("""
            UPDATE dbo.ListaPersonal SET NombreLista = @NombreLista
            WHERE IdLista = @IdLista AND IdUsuario = @IdUsuario;
            SELECT @@ROWCOUNT;
            """,
            [Lista(idLista), Usuario(idUsuario), SqlParameterHelper.Create("@NombreLista", nombre, SqlDbType.NVarChar)]);

    public Task<bool> EliminarAsync(int idUsuario, int idLista) =>
        AfectoFilaAsync("""
            DELETE FROM dbo.ListaPersonal WHERE IdLista = @IdLista AND IdUsuario = @IdUsuario;
            SELECT @@ROWCOUNT;
            """, [Lista(idLista), Usuario(idUsuario)]);

    public Task AgregarAsync(int idUsuario, int idLista, int idContenido) =>
        dataAccess.ExecuteNonQueryStoredProcedureAsync($"dbo.{DatabaseObjects.StoredProcedures.InsertContenidoALista}",
            [Lista(idLista), Usuario(idUsuario), SqlParameterHelper.Create("@IdContenido", idContenido, SqlDbType.Int)]);

    public Task<bool> QuitarAsync(int idUsuario, int idLista, int idDetalle) =>
        AfectoFilaAsync("""
            DELETE d FROM dbo.ListaDetalle d
            JOIN dbo.ListaPersonal l ON l.IdLista = d.IdLista
            WHERE l.IdLista = @IdLista AND l.IdUsuario = @IdUsuario AND d.IdListaDetalle = @IdDetalle;
            SELECT @@ROWCOUNT;
            """, [Lista(idLista), Usuario(idUsuario), SqlParameterHelper.Create("@IdDetalle", idDetalle, SqlDbType.Int)]);

    private async Task<bool> AfectoFilaAsync(string sql, SqlParameter[] parametros) =>
        await dataAccess.ExecuteScalarAsync(sql, parametros) is 1;

    private static SqlParameter Lista(int id) => SqlParameterHelper.Create("@IdLista", id, SqlDbType.Int);
    private static SqlParameter Usuario(int id) => SqlParameterHelper.Create("@IdUsuario", id, SqlDbType.Int);

    private static ListaPersonal MapearLista(DataRow fila) =>
        new(fila.Field<int>("IdLista"), fila.Field<string>("NombreLista")!, fila.Field<bool>("EstadoActiva"));
}
