using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc.ModelBinding;
using Microsoft.AspNetCore.Mvc.Rendering;

namespace ResenasContenidoDigitalWeb.Models.ViewModels;

public class ContenidoCreateViewModel
{
    [BindNever]
    public int? IdContenido { get; set; }

    [Required(ErrorMessage = "El título es obligatorio.")]
    [StringLength(150, ErrorMessage = "El título admite hasta 150 caracteres.")]
    [Display(Name = "Título")]
    public string Titulo { get; set; } = string.Empty;

    [Required(ErrorMessage = "La descripción es obligatoria.")]
    [StringLength(500, ErrorMessage = "La descripción admite hasta 500 caracteres.")]
    [Display(Name = "Descripción")]
    public string Descripcion { get; set; } = string.Empty;

    [Required(ErrorMessage = "La fecha de lanzamiento es obligatoria.")]
    [DataType(DataType.Date)]
    [Display(Name = "Fecha de lanzamiento")]
    public DateTime? FechaLanzamiento { get; set; }

    [Range(1, int.MaxValue, ErrorMessage = "La duración debe ser mayor que cero.")]
    [Display(Name = "Duración en minutos (opcional)")]
    public int? DuracionMinutos { get; set; }

    [Required(ErrorMessage = "El tipo de contenido es obligatorio.")]
    [Range(1, int.MaxValue, ErrorMessage = "Selecciona un tipo válido.")]
    [Display(Name = "Tipo de contenido")]
    public int? IdTipoContenido { get; set; }

    [Required(ErrorMessage = "La clasificación es obligatoria.")]
    [Range(1, int.MaxValue, ErrorMessage = "Selecciona una clasificación válida.")]
    [Display(Name = "Clasificación de edad")]
    public int? IdClasificacion { get; set; }

    [Display(Name = "Géneros")]
    public List<int> GenerosSeleccionados { get; set; } = [];

    [BindNever]
    public List<SelectListItem> TiposContenido { get; set; } = [];
    [BindNever]
    public List<SelectListItem> Clasificaciones { get; set; } = [];
    [BindNever]
    public List<SelectListItem> Generos { get; set; } = [];
}
