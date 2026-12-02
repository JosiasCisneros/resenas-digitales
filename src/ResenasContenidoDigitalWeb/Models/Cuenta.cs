namespace ResenasContenidoDigitalWeb.Models;

public sealed record Cuenta(int IdUsuario, string NombreUsuario, string NombreRol)
{
    public const string RolUsuario = "Usuario";
    public const string RolAdministrador = "Administrador";
}
