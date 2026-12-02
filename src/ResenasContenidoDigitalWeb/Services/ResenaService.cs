using System.Data;
using Microsoft.Data.SqlClient;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Services;

public class ResenaService(IDataAccess dataAccess) : IResenaService
{
    public Task InsertarResenaAsync(int idUsuario, int idContenido, int calificacion, string comentario) =>
        GuardarAsync(DatabaseObjects.StoredProcedures.InsertResena, idUsuario, "@IdContenido", idContenido, calificacion, comentario);

    public Task EditarResenaAsync(int idUsuario, int idResena, int calificacion, string comentario) =>
        GuardarAsync(DatabaseObjects.StoredProcedures.EditarResena, idUsuario, "@IdResena", idResena, calificacion, comentario);

    private Task GuardarAsync(string procedimiento, int idUsuario, string parametroId, int id, int calificacion, string comentario) =>
        dataAccess.ExecuteNonQueryStoredProcedureAsync(procedimiento,
            [
                new SqlParameter("@IdUsuario", SqlDbType.Int) { Value = idUsuario },
                new SqlParameter(parametroId, SqlDbType.Int) { Value = id },
                new SqlParameter("@Calificacion", SqlDbType.Int) { Value = calificacion },
                new SqlParameter("@Comentario", SqlDbType.NVarChar, -1) { Value = comentario }
            ]);

    public Task<IReadOnlyList<ResenaPropia>> ConsultarPropiasAsync(int idUsuario) =>
        ConsultarPropiasAsync(idUsuario, null);

    public async Task<ResenaPropia?> ConsultarPropiaAsync(int idUsuario, int idResena) =>
        (await ConsultarPropiasAsync(idUsuario, idResena)).SingleOrDefault();

    private async Task<IReadOnlyList<ResenaPropia>> ConsultarPropiasAsync(int idUsuario, int? idResena)
    {
        var table = await dataAccess.ExecuteQueryAsync("""
            SELECT r.IdResena, r.Calificacion, r.Comentario, r.EstadoVisible,
                   c.Titulo, c.EstadoActivo, c.PromedioCalificacion
            FROM dbo.Resena r
            INNER JOIN dbo.Contenido c ON c.IdContenido = r.IdContenido
            WHERE r.IdUsuario = @IdUsuario AND (@IdResena IS NULL OR r.IdResena = @IdResena)
            ORDER BY r.FechaResena DESC, r.IdResena DESC
            """,
            [
                SqlParameterHelper.Create("@IdUsuario", idUsuario, SqlDbType.Int),
                SqlParameterHelper.Create("@IdResena", idResena, SqlDbType.Int)
            ]);

        return table.Rows.Cast<DataRow>().Select(row => new ResenaPropia(
            row.Field<int>("IdResena"),
            row.Field<string>("Titulo")!,
            row.Field<int>("Calificacion"),
            row.Field<string>("Comentario")!,
            row.Field<bool>("EstadoVisible"),
            row.Field<bool>("EstadoActivo"),
            row.Field<decimal>("PromedioCalificacion"))).ToList();
    }

    public async Task<IReadOnlyList<ResenaModerable>> ConsultarModerablesAsync()
    {
        var tabla = await dataAccess.ExecuteQueryAsync("""
            SELECT r.IdResena, c.Titulo, u.NombreUsuario, r.Calificacion, r.Comentario, r.EstadoVisible, c.EstadoActivo
            FROM dbo.Resena r
            JOIN dbo.Contenido c ON c.IdContenido = r.IdContenido
            JOIN dbo.Usuario u ON u.IdUsuario = r.IdUsuario
            ORDER BY r.FechaResena DESC, r.IdResena DESC
            """);

        return tabla.Rows.Cast<DataRow>().Select(fila => new ResenaModerable(
            fila.Field<int>("IdResena"), fila.Field<string>("Titulo")!, fila.Field<string>("NombreUsuario")!,
            fila.Field<int>("Calificacion"), fila.Field<string>("Comentario")!,
            fila.Field<bool>("EstadoVisible"), fila.Field<bool>("EstadoActivo"))).ToList();
    }

    public Task CambiarVisibilidadAsync(int id, bool visible) =>
        dataAccess.ExecuteNonQueryStoredProcedureAsync("dbo.sp_ModerarResena",
            [
                SqlParameterHelper.Create("@IdResena", id, SqlDbType.Int),
                SqlParameterHelper.Create("@Visible", visible, SqlDbType.Bit)
            ]);

    public Task<DataTable> ConsultarContenidosActivosAsync() =>
        dataAccess.ExecuteQueryAsync("""
            SELECT IdContenido, Titulo, PromedioCalificacion
            FROM dbo.Contenido
            WHERE EstadoActivo = 1
            ORDER BY Titulo, IdContenido
            """);
}
