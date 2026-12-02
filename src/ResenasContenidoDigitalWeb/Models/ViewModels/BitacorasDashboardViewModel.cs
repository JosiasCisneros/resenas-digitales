namespace ResenasContenidoDigitalWeb.Models.ViewModels;

public class BitacorasDashboardViewModel
{
    public List<BitacoraItemViewModel> BitacoraResena { get; set; } = new();
    public List<BitacoraItemViewModel> BitacoraContenido { get; set; } = new();
}

public class BitacoraItemViewModel
{
    public string IdReferencia { get; set; } = string.Empty;
    public string Accion { get; set; } = string.Empty;
    public string FechaAccion { get; set; } = string.Empty;
    public string UsuarioSistema { get; set; } = string.Empty;
    public string ValorAnterior { get; set; } = string.Empty;
    public string ValorNuevo { get; set; } = string.Empty;
}
