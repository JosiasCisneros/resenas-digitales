using System.Data;
using System.Text.Json;
using Microsoft.Data.SqlClient;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Services;

public class ContenidoService(IDataAccess dataAccess) : IContenidoService
{
    private const string ColumnasPublicas = """
        c.IdContenido, c.Titulo, c.Descripcion, c.FechaLanzamiento, c.DuracionMinutos,
        t.NombreTipoContenido AS Tipo, e.NombreClasificacion AS Clasificacion,
        c.PromedioCalificacion,
        (SELECT STRING_AGG(CONVERT(nvarchar(max), g.NombreGenero), N', ')
                    WITHIN GROUP (ORDER BY g.NombreGenero, g.IdGenero)
         FROM dbo.ContenidoGenero cg
         JOIN dbo.Genero g ON g.IdGenero = cg.IdGenero
         WHERE cg.IdContenido = c.IdContenido) AS Generos
        """;

    private const string OrigenPublico = """
        FROM dbo.Contenido c
        JOIN dbo.TipoContenido t ON t.IdTipoContenido = c.IdTipoContenido
        JOIN dbo.ClasificacionEdad e ON e.IdClasificacion = c.IdClasificacion
        WHERE c.EstadoActivo = 1
        """;

    public async Task<IReadOnlyList<ContenidoPublico>> BuscarAsync(CatalogoFiltro filtro, int tamano)
    {
        var titulo = filtro.Titulo?.Trim().Replace("~", "~~").Replace("%", "~%").Replace("_", "~_").Replace("[", "~[");
        var patron = string.IsNullOrEmpty(titulo) ? null : $"%{titulo}%";
        var tabla = await dataAccess.ExecuteQueryAsync($"""
            SELECT {ColumnasPublicas}
            {OrigenPublico}
              AND (@Titulo IS NULL OR c.Titulo LIKE @Titulo ESCAPE N'~')
              AND (@Tipo IS NULL OR c.IdTipoContenido = @Tipo)
              AND (@Genero IS NULL OR EXISTS (
                  SELECT 1 FROM dbo.ContenidoGenero cg WHERE cg.IdContenido = c.IdContenido AND cg.IdGenero = @Genero
              ))
            ORDER BY c.Titulo, c.IdContenido
            OFFSET @Inicio ROWS FETCH NEXT @Cantidad ROWS ONLY
            """,
            [
                SqlParameterHelper.Create("@Titulo", patron, SqlDbType.NVarChar),
                SqlParameterHelper.Create("@Tipo", filtro.Tipo, SqlDbType.Int),
                SqlParameterHelper.Create("@Genero", filtro.Genero, SqlDbType.Int),
                SqlParameterHelper.Create("@Inicio", (filtro.Pagina - 1) * tamano, SqlDbType.Int),
                SqlParameterHelper.Create("@Cantidad", tamano + 1, SqlDbType.Int)
            ]);
        return tabla.Rows.Cast<DataRow>().Select(MapearPublico).ToList();
    }

    public async Task<FichaContenido?> ConsultarFichaAsync(int id)
    {
        var tabla = await dataAccess.ExecuteQueryAsync($"""
            SELECT {ColumnasPublicas},
                (SELECT u.NombreUsuario AS Autor, r.Calificacion, r.Comentario, r.FechaResena AS Fecha
                 FROM dbo.Resena r
                 JOIN dbo.Usuario u ON u.IdUsuario = r.IdUsuario
                 WHERE r.IdContenido = c.IdContenido AND r.EstadoVisible = 1
                 ORDER BY r.FechaResena DESC, r.IdResena DESC
                 FOR JSON PATH) AS Resenas
            {OrigenPublico} AND c.IdContenido = @Id
            """, [SqlParameterHelper.Create("@Id", id, SqlDbType.Int)]);
        if (tabla.Rows.Count == 0)
        {
            return null;
        }

        var fila = tabla.Rows[0];
        var resenas = JsonSerializer.Deserialize<List<ResenaPublica>>(fila.Field<string>("Resenas") ?? "[]") ?? [];
        return new FichaContenido(MapearPublico(fila), resenas);
    }

    public async Task<OpcionesCatalogo> ConsultarOpcionesAsync()
    {
        var tabla = await dataAccess.ExecuteQueryAsync("""
            SELECT 1 AS Grupo, IdTipoContenido AS Id, NombreTipoContenido AS Nombre FROM dbo.TipoContenido
            UNION ALL
            SELECT 2, IdClasificacion, NombreClasificacion FROM dbo.ClasificacionEdad
            UNION ALL
            SELECT 3, IdGenero, NombreGenero FROM dbo.Genero
            ORDER BY Grupo, Nombre, Id
            """);
        var opciones = tabla.Rows.Cast<DataRow>().ToLookup(
            fila => fila.Field<int>("Grupo"), fila => new OpcionCatalogo(fila.Field<int>("Id"), fila.Field<string>("Nombre")!));
        return new OpcionesCatalogo(opciones[1].ToList(), opciones[2].ToList(), opciones[3].ToList());
    }

    public async Task<IReadOnlyList<ContenidoAdministrable>> ConsultarAdministrablesAsync()
    {
        var tabla = await dataAccess.ExecuteQueryAsync("""
            SELECT IdContenido, Titulo, EstadoActivo FROM dbo.Contenido ORDER BY Titulo, IdContenido
            """);
        return tabla.Rows.Cast<DataRow>().Select(fila => new ContenidoAdministrable(
            fila.Field<int>("IdContenido"), fila.Field<string>("Titulo")!, fila.Field<bool>("EstadoActivo"))).ToList();
    }

    public async Task<ContenidoCreateViewModel?> ConsultarEdicionAsync(int id)
    {
        var parametro = SqlParameterHelper.Create("@Id", id, SqlDbType.Int);
        var tabla = await dataAccess.ExecuteQueryAsync("""
            SELECT c.Titulo, c.Descripcion, c.FechaLanzamiento, c.DuracionMinutos, c.IdTipoContenido,
                   c.IdClasificacion, cg.IdGenero
            FROM dbo.Contenido c
            LEFT JOIN dbo.ContenidoGenero cg ON cg.IdContenido = c.IdContenido
            WHERE c.IdContenido = @Id
            """, [parametro]);
        if (tabla.Rows.Count == 0)
        {
            return null;
        }

        var fila = tabla.Rows[0];
        return new ContenidoCreateViewModel
        {
            IdContenido = id,
            Titulo = fila.Field<string>("Titulo")!,
            Descripcion = fila.Field<string>("Descripcion")!,
            FechaLanzamiento = fila.Field<DateTime>("FechaLanzamiento"),
            DuracionMinutos = fila.Field<int?>("DuracionMinutos"),
            IdTipoContenido = fila.Field<int>("IdTipoContenido"),
            IdClasificacion = fila.Field<int>("IdClasificacion"),
            GenerosSeleccionados = tabla.Rows.Cast<DataRow>().Where(f => !f.IsNull("IdGenero"))
                .Select(f => f.Field<int>("IdGenero")).ToList()
        };
    }

    public Task GuardarAsync(int? id, ContenidoCreateViewModel model)
    {
        var generos = new DataTable();
        generos.Columns.Add("IdGenero", typeof(int));
        foreach (var genero in model.GenerosSeleccionados.Distinct())
        {
            generos.Rows.Add(genero);
        }

        return dataAccess.ExecuteNonQueryStoredProcedureAsync("dbo.sp_GuardarContenido",
            [
                SqlParameterHelper.Create("@IdContenido", id, SqlDbType.Int),
                SqlParameterHelper.Create("@Titulo", model.Titulo.Trim(), SqlDbType.VarChar),
                SqlParameterHelper.Create("@Descripcion", model.Descripcion.Trim(), SqlDbType.VarChar),
                SqlParameterHelper.Create("@FechaLanzamiento", model.FechaLanzamiento, SqlDbType.Date),
                SqlParameterHelper.Create("@DuracionMinutos", model.DuracionMinutos, SqlDbType.Int),
                SqlParameterHelper.Create("@IdTipoContenido", model.IdTipoContenido, SqlDbType.Int),
                SqlParameterHelper.Create("@IdClasificacion", model.IdClasificacion, SqlDbType.Int),
                new SqlParameter("@Generos", SqlDbType.Structured) { TypeName = "dbo.GenerosContenido", Value = generos }
            ]);
    }

    public async Task<bool> CambiarEstadoAsync(int id, bool activo) =>
        (int)(await dataAccess.ExecuteScalarAsync("""
            UPDATE dbo.Contenido SET EstadoActivo = @Activo WHERE IdContenido = @Id;
            SELECT @@ROWCOUNT;
            """,
            [
                SqlParameterHelper.Create("@Id", id, SqlDbType.Int),
                SqlParameterHelper.Create("@Activo", activo, SqlDbType.Bit)
            ]))! == 1;

    private static ContenidoPublico MapearPublico(DataRow fila) => new(
        fila.Field<int>("IdContenido"), fila.Field<string>("Titulo")!, fila.Field<string>("Descripcion")!,
        fila.Field<DateTime>("FechaLanzamiento"), fila.Field<int?>("DuracionMinutos"), fila.Field<string>("Tipo")!,
        fila.Field<string>("Clasificacion")!, fila.Field<string>("Generos") ?? string.Empty,
        fila.Field<decimal>("PromedioCalificacion"));
}
