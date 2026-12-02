using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Controllers;

[Authorize(Roles = Cuenta.RolAdministrador)]
public class ModeracionController(IResenaService resenas) : Controller
{
    [HttpGet]
    public async Task<IActionResult> Index() => View(await resenas.ConsultarModerablesAsync());

    [HttpPost]
    public async Task<IActionResult> Visibilidad([FromRoute] int id, bool? visible)
    {
        if (!ModelState.IsValid || visible is null)
        {
            return BadRequest("Indica la visibilidad de la reseña.");
        }

        try
        {
            await resenas.CambiarVisibilidadAsync(id, visible.Value);
            return RedirectToAction(nameof(Index));
        }
        catch (DatabaseException ex) when (ex.Numero == 51014)
        {
            return NotFound();
        }
    }
}
