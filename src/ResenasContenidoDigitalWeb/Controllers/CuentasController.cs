using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Controllers;

[Authorize(Roles = Cuenta.RolAdministrador)]
public class CuentasController(IUsuarioService usuarios) : Controller
{
    [HttpGet]
    public async Task<IActionResult> Index() => View(await usuarios.ConsultarAdministrablesAsync());

    [HttpPost]
    public async Task<IActionResult> Estado([FromRoute] int id, bool? activo)
    {
        if (!ModelState.IsValid || activo is null)
        {
            return BadRequest("Indica el estado de la cuenta.");
        }

        return await usuarios.CambiarEstadoAsync(id, activo.Value) ? RedirectToAction(nameof(Index)) : NotFound();
    }
}
