using System.ComponentModel.DataAnnotations;

namespace ResenasContenidoDigitalWeb.Models.ViewModels;

public class CatalogoFiltro
{
    [StringLength(150)]
    public string? Titulo { get; set; }

    [Range(1, int.MaxValue)]
    public int? Tipo { get; set; }

    [Range(1, int.MaxValue)]
    public int? Genero { get; set; }

    [Range(1, 10000)]
    public int Pagina { get; set; } = 1;
}

public sealed record CatalogoViewModel(
    CatalogoFiltro Filtro, OpcionesCatalogo Opciones, IReadOnlyList<ContenidoPublico> Contenidos, bool HaySiguiente);
