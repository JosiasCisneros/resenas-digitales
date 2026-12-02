using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc.ModelBinding;
using Microsoft.AspNetCore.Mvc.Rendering;

namespace ResenasContenidoDigitalWeb.Models.ViewModels;

public class ResenaCreateViewModel : ResenaInputViewModel
{
    [Required(ErrorMessage = "El contenido es obligatorio.")]
    [Range(1, int.MaxValue, ErrorMessage = "Selecciona un contenido válido.")]
    [Display(Name = "Contenido")]
    public int? IdContenido { get; set; }

    [BindNever]
    public List<SelectListItem> Contenidos { get; set; } = [];

    [BindNever]
    public bool CargaFallida { get; set; }
}
