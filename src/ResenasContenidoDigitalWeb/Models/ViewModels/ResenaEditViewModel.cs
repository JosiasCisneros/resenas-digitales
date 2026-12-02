namespace ResenasContenidoDigitalWeb.Models.ViewModels;

public class ResenaEditViewModel : ResenaInputViewModel
{
    public int IdResena { get; init; }
    public string Titulo { get; init; } = string.Empty;
    public bool ContenidoActivo { get; init; }
}
