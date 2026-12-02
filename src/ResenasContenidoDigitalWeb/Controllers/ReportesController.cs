using System.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Controllers;

[Authorize(Roles = Cuenta.RolAdministrador)]
public class ReportesController(IReporteService reportes) : Controller
{
    [HttpGet]
    public async Task<IActionResult> Index()
    {
        var calificados = await reportes.ConsultarContenidosMejorCalificadosAsync();
        var cantidad = await reportes.ConsultarCantidadResenasPorContenidoAsync();
        var usuarios = await reportes.ConsultarUsuariosMasActivosAsync();
        var generos = await reportes.ConsultarContenidosPorGeneroAsync();

        return View(new ReportesDashboardViewModel
        {
            ColumnasContenidosMejorCalificados = ObtenerColumnas(calificados),
            ContenidosMejorCalificados = ConvertirTabla(calificados),
            ColumnasCantidadResenasPorContenido = ObtenerColumnas(cantidad),
            CantidadResenasPorContenido = ConvertirTabla(cantidad),
            ColumnasUsuariosMasActivos = ObtenerColumnas(usuarios),
            UsuariosMasActivos = ConvertirTabla(usuarios),
            ColumnasContenidosPorGenero = ObtenerColumnas(generos),
            ContenidosPorGenero = ConvertirTabla(generos)
        });
    }

    private static List<string> ObtenerColumnas(DataTable table) =>
        table.Columns.Cast<DataColumn>().Select(c => c.ColumnName).ToList();

    private static List<Dictionary<string, string>> ConvertirTabla(DataTable table)
    {
        var resultados = new List<Dictionary<string, string>>();

        foreach (DataRow row in table.Rows)
        {
            var item = new Dictionary<string, string>();
            foreach (DataColumn column in table.Columns)
            {
                item[column.ColumnName] = column.ColumnName == "PromedioCalificacion" && row[column] is 0m
                    ? "Sin reseñas"
                    : Convert.ToString(row[column]) ?? string.Empty;
            }
            resultados.Add(item);
        }

        return resultados;
    }
}
