namespace ResenasContenidoDigitalWeb.Models.ViewModels;

public class ReportesDashboardViewModel
{
    public List<string> ColumnasContenidosMejorCalificados { get; set; } = new();
    public List<Dictionary<string, string>> ContenidosMejorCalificados { get; set; } = new();

    public List<string> ColumnasCantidadResenasPorContenido { get; set; } = new();
    public List<Dictionary<string, string>> CantidadResenasPorContenido { get; set; } = new();

    public List<string> ColumnasUsuariosMasActivos { get; set; } = new();
    public List<Dictionary<string, string>> UsuariosMasActivos { get; set; } = new();

    public List<string> ColumnasContenidosPorGenero { get; set; } = new();
    public List<Dictionary<string, string>> ContenidosPorGenero { get; set; } = new();
}
