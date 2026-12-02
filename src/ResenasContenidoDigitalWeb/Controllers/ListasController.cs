using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Controllers;

[Authorize(Roles = Cuenta.RolUsuario + "," + Cuenta.RolAdministrador)]
[ResponseCache(Location = ResponseCacheLocation.None, NoStore = true)]
public class ListasController(IListaPersonalService listas) : Controller
{
    [HttpGet]
    public async Task<IActionResult> Index()
    {
        if (!ObtenerUsuario(out var usuario))
        {
            return Challenge();
        }

        return View(new ListasIndexViewModel { Listas = await listas.ConsultarPropiasAsync(usuario) });
    }

    [HttpGet]
    public async Task<IActionResult> Detalle([FromRoute] int id)
    {
        if (!ObtenerUsuario(out var usuario))
        {
            return Challenge();
        }

        return await MostrarDetalleAsync(usuario, id);
    }

    [HttpPost]
    public async Task<IActionResult> Crear(NombreListaViewModel model)
    {
        if (!ObtenerUsuario(out var usuario))
        {
            return Challenge();
        }

        if (!ModelState.IsValid)
        {
            return View(nameof(Index), new ListasIndexViewModel
            {
                Nombre = model.Nombre,
                Listas = await listas.ConsultarPropiasAsync(usuario)
            });
        }

        var id = await listas.CrearAsync(usuario, model.Nombre);
        return RedirectToAction(nameof(Detalle), new { id });
    }

    [HttpPost]
    public async Task<IActionResult> Renombrar([FromRoute] int id, NombreListaViewModel model)
    {
        if (!ObtenerUsuario(out var usuario))
        {
            return Challenge();
        }

        if (!ModelState.IsValid)
        {
            return await MostrarDetalleAsync(usuario, id);
        }

        return await listas.RenombrarAsync(usuario, id, model.Nombre)
            ? RedirectToAction(nameof(Detalle), new { id })
            : NotFound();
    }

    [HttpPost]
    public async Task<IActionResult> Eliminar([FromRoute] int id)
    {
        if (!ObtenerUsuario(out var usuario))
        {
            return Challenge();
        }

        return await listas.EliminarAsync(usuario, id) ? RedirectToAction(nameof(Index)) : NotFound();
    }

    [HttpPost]
    public async Task<IActionResult> Agregar([FromRoute] int id, [FromForm] int? idContenido)
    {
        if (!ObtenerUsuario(out var usuario))
        {
            return Challenge();
        }

        if (!ModelState.IsValid || idContenido is null or <= 0)
        {
            ModelState.AddModelError(string.Empty, "Selecciona un contenido disponible.");
            return await MostrarDetalleAsync(usuario, id);
        }

        try
        {
            await listas.AgregarAsync(usuario, id, idContenido.Value);
        }
        catch (DatabaseException ex) when (ex.Numero == 51101)
        {
            return NotFound();
        }
        catch (DatabaseException ex)
        {
            TempData["ErrorLista"] = ex.Numero switch
            {
                51102 or 2601 or 2627 => "Este contenido ya está en la lista.",
                51103 => "Esta lista está inactiva.",
                51105 => "El contenido no está disponible.",
                _ => "No fue posible agregar el contenido. Intenta de nuevo."
            };
        }

        return RedirectToAction(nameof(Detalle), new { id });
    }

    [HttpPost]
    public async Task<IActionResult> Quitar([FromRoute] int id, [FromForm] int idDetalle)
    {
        if (!ObtenerUsuario(out var usuario))
        {
            return Challenge();
        }

        return await listas.QuitarAsync(usuario, id, idDetalle)
            ? RedirectToAction(nameof(Detalle), new { id })
            : NotFound();
    }

    private async Task<IActionResult> MostrarDetalleAsync(int usuario, int id)
    {
        var detalle = await listas.ConsultarDetalleAsync(usuario, id);
        if (detalle is null)
        {
            return NotFound();
        }

        return View(nameof(Detalle), new ListaDetalleViewModel
        {
            Nombre = detalle.Lista.Nombre,
            Detalle = detalle,
            Disponibles = detalle.Lista.Activa ? await listas.ConsultarDisponiblesAsync(usuario, id) : []
        });
    }

    private bool ObtenerUsuario(out int idUsuario) =>
        int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out idUsuario);
}
