using System.ComponentModel.DataAnnotations;

namespace ResenasContenidoDigitalWeb.Models.ViewModels;

public class NombreListaViewModel
{
    private string _nombre = string.Empty;

    [Required(ErrorMessage = "El nombre es obligatorio.")]
    [StringLength(100, ErrorMessage = "El nombre admite hasta 100 caracteres.")]
    public string Nombre
    {
        get => _nombre;
        set => _nombre = value?.Trim() ?? string.Empty;
    }
}

public class ListasIndexViewModel : NombreListaViewModel
{
    public required IReadOnlyList<ListaPersonal> Listas { get; init; }
}

public class ListaDetalleViewModel : NombreListaViewModel
{
    public required DetalleLista Detalle { get; init; }
    public required IReadOnlyList<OpcionCatalogo> Disponibles { get; init; }
}
