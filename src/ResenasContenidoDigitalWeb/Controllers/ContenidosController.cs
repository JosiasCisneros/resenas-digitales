using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Controllers;

[Authorize(Roles = Cuenta.RolAdministrador)]
public class ContenidosController(IContenidoService contenidos) : Controller
{
    [HttpGet]
    public async Task<IActionResult> Index() => View(await contenidos.ConsultarAdministrablesAsync());

    [HttpGet]
    public async Task<IActionResult> Create()
    {
        var model = new ContenidoCreateViewModel();
        CargarOpciones(model, await contenidos.ConsultarOpcionesAsync());
        return View("Formulario", model);
    }

    [HttpPost]
    public Task<IActionResult> Create(ContenidoCreateViewModel model) => GuardarAsync(null, model);

    [HttpGet]
    public async Task<IActionResult> Edit([FromRoute] int id)
    {
        var model = await contenidos.ConsultarEdicionAsync(id);
        if (model is null)
        {
            return NotFound();
        }

        CargarOpciones(model, await contenidos.ConsultarOpcionesAsync());
        return View("Formulario", model);
    }

    [HttpPost]
    public Task<IActionResult> Edit([FromRoute] int id, ContenidoCreateViewModel model) => GuardarAsync(id, model);

    [HttpPost]
    public async Task<IActionResult> Estado([FromRoute] int id, bool? activo)
    {
        if (!ModelState.IsValid || activo is null)
        {
            return BadRequest("Indica el estado del contenido.");
        }

        return await contenidos.CambiarEstadoAsync(id, activo.Value) ? RedirectToAction(nameof(Index)) : NotFound();
    }

    private async Task<IActionResult> GuardarAsync(int? id, ContenidoCreateViewModel model)
    {
        model.IdContenido = id;
        if (id is <= 0)
        {
            return NotFound();
        }

        var opciones = await contenidos.ConsultarOpcionesAsync();
        if (model.IdTipoContenido.HasValue && !opciones.Tipos.Any(o => o.Id == model.IdTipoContenido))
        {
            ModelState.AddModelError(nameof(model.IdTipoContenido), "Selecciona un tipo válido.");
        }
        if (model.IdClasificacion.HasValue && !opciones.Clasificaciones.Any(o => o.Id == model.IdClasificacion))
        {
            ModelState.AddModelError(nameof(model.IdClasificacion), "Selecciona una clasificación válida.");
        }
        var generos = opciones.Generos.Select(o => o.Id).ToHashSet();
        if (model.GenerosSeleccionados.Any(g => !generos.Contains(g)))
        {
            ModelState.AddModelError(nameof(model.GenerosSeleccionados), "Selecciona géneros del catálogo.");
        }

        if (ModelState.IsValid)
        {
            try
            {
                await contenidos.GuardarAsync(id, model);
                TempData["SuccessMessage"] = "El contenido se guardó correctamente.";
                return RedirectToAction(nameof(Index));
            }
            catch (DatabaseException ex) when (ex.Numero == 51020)
            {
                return NotFound();
            }
            catch (ApplicationException)
            {
                ModelState.AddModelError(string.Empty, "No fue posible guardar el contenido.");
            }
        }

        CargarOpciones(model, opciones);
        return View("Formulario", model);
    }

    private static void CargarOpciones(ContenidoCreateViewModel model, OpcionesCatalogo opciones)
    {
        model.TiposContenido = CrearOpciones(opciones.Tipos);
        model.Clasificaciones = CrearOpciones(opciones.Clasificaciones);
        model.Generos = CrearOpciones(opciones.Generos);
    }

    private static List<SelectListItem> CrearOpciones(IEnumerable<OpcionCatalogo> opciones) =>
        opciones.Select(o => new SelectListItem(o.Nombre, o.Id.ToString())).ToList();
}
