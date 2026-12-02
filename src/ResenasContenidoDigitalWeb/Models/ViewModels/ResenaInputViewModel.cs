using System.ComponentModel.DataAnnotations;

namespace ResenasContenidoDigitalWeb.Models.ViewModels;

public class ResenaInputViewModel
{
    [Required(ErrorMessage = "La calificación es obligatoria.")]
    [Range(1, 10, ErrorMessage = "La calificación debe ser un entero de 1 a 10.")]
    [Display(Name = "Calificación")]
    public int? Calificacion { get; set; }

    [Required(ErrorMessage = "El comentario es obligatorio.")]
    [StringLength(500, ErrorMessage = "El comentario admite hasta 500 caracteres.")]
    [Display(Name = "Comentario")]
    public string Comentario { get; set; } = string.Empty;
}
