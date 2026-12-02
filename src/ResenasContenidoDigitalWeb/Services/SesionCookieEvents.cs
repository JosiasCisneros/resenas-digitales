using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Diagnostics;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Services;

public sealed class SesionCookieEvents(IUsuarioService usuarios) : CookieAuthenticationEvents
{
    public override async Task ValidatePrincipal(CookieValidatePrincipalContext context)
    {
        // La ruta de error también debe funcionar si falló la comprobación de la cuenta.
        if (context.HttpContext.Features.Get<IExceptionHandlerFeature>() is not null)
        {
            context.RejectPrincipal();
            return;
        }

        var principal = context.Principal;
        var cuenta = int.TryParse(principal?.FindFirstValue(ClaimTypes.NameIdentifier), out var idUsuario)
            ? await usuarios.ConsultarCuentaActivaAsync(idUsuario)
            : null;

        if (cuenta is null || !principal!.IsInRole(cuenta.NombreRol))
        {
            context.RejectPrincipal();
            await context.HttpContext.SignOutAsync(context.Scheme.Name);
        }
    }

    public override Task RedirectToAccessDenied(RedirectContext<CookieAuthenticationOptions> context)
    {
        context.Response.StatusCode = StatusCodes.Status403Forbidden;
        return Task.CompletedTask;
    }
}
