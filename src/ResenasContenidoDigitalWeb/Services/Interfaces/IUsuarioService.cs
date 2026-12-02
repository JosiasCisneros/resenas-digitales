using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Models.ViewModels;

namespace ResenasContenidoDigitalWeb.Services.Interfaces;

public interface IUsuarioService
{
    Task<bool> RegistrarAsync(UsuarioCreateViewModel model);
    Task<Cuenta?> AutenticarAsync(string correo, string contrasena);
    Task<Cuenta?> ConsultarCuentaActivaAsync(int idUsuario);
    Task<IReadOnlyList<UsuarioAdministrable>> ConsultarAdministrablesAsync();
    Task<bool> CambiarEstadoAsync(int id, bool activo);
}
