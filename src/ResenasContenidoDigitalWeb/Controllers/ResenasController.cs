using System.Data;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Controllers;

[Authorize(Roles = Cuenta.RolUsuario + "," + Cuenta.RolAdministrador)]
public class ResenasController(IResenaService resenas) : Controller
{
    [HttpGet]
    public async Task<IActionResult> Index()
    {
        if (!ObtenerUsuario(out var idUsuario))
        {
            return Challenge();
        }

        return View(await resenas.ConsultarPropiasAsync(idUsuario));
    }

    [HttpGet]
    public async Task<IActionResult> Create()
    {
        var model = new ResenaCreateViewModel();
        await CargarContenidosAsync(model);
        return View(model);
    }

    [HttpPost]
    public async Task<IActionResult> Create(ResenaCreateViewModel model)
    {
        if (!ObtenerUsuario(out var idUsuario))
        {
            return Challenge();
        }

        if (ModelState.IsValid)
        {
            try
            {
                await resenas.InsertarResenaAsync(idUsuario, model.IdContenido!.Value, model.Calificacion!.Value, model.Comentario);
                TempData["SuccessMessage"] = "La reseña fue registrada correctamente.";
                return RedirectToAction(nameof(Index));
            }
            catch (DatabaseException ex)
            {
                AgregarError(ex);
            }
        }

        await CargarContenidosAsync(model);
        return View(model);
    }

    [HttpGet]
    public async Task<IActionResult> Edit([FromRoute] int id)
    {
        if (!ObtenerUsuario(out var idUsuario))
        {
            return Challenge();
        }

        var resena = await resenas.ConsultarPropiaAsync(idUsuario, id);
        return resena is null
            ? NotFound()
            : View(PrepararEdicion(resena, resena.Calificacion, resena.Comentario));
    }

    [HttpPost]
    public async Task<IActionResult> Edit([FromRoute] int id, ResenaInputViewModel model)
    {
        if (!ObtenerUsuario(out var idUsuario))
        {
            return Challenge();
        }

        var resena = await resenas.ConsultarPropiaAsync(idUsuario, id);
        if (resena is null)
        {
            return NotFound();
        }

        if (ModelState.IsValid)
        {
            try
            {
                await resenas.EditarResenaAsync(idUsuario, id, model.Calificacion!.Value, model.Comentario);
                TempData["SuccessMessage"] = "La reseña fue actualizada correctamente.";
                return RedirectToAction(nameof(Index));
            }
            catch (DatabaseException ex) when (ex.Numero == 51014)
            {
                return NotFound();
            }
            catch (DatabaseException ex)
            {
                AgregarError(ex);
            }
        }

        return View(PrepararEdicion(resena, model.Calificacion, model.Comentario));
    }

    private bool ObtenerUsuario(out int idUsuario) =>
        int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out idUsuario);

    private async Task CargarContenidosAsync(ResenaCreateViewModel model)
    {
        try
        {
            var contenidos = await resenas.ConsultarContenidosActivosAsync();
            model.Contenidos = contenidos.Rows.Cast<DataRow>().Select(row =>
            {
                var titulo = row.Field<string>("Titulo");
                var promedio = row.Field<decimal>("PromedioCalificacion");
                var etiqueta = promedio == 0 ? "Sin reseñas" : promedio.ToString("0.00");
                return new SelectListItem($"{titulo} ({etiqueta})", row.Field<int>("IdContenido").ToString());
            }).ToList();
        }
        catch (ApplicationException)
        {
            model.CargaFallida = true;
            Response.StatusCode = StatusCodes.Status503ServiceUnavailable;
            ModelState.AddModelError(string.Empty, "No fue posible cargar los contenidos disponibles. Intenta de nuevo.");
        }
    }

    private static ResenaEditViewModel PrepararEdicion(ResenaPropia resena, int? calificacion, string comentario) =>
        new()
        {
            IdResena = resena.IdResena,
            Titulo = resena.Titulo,
            ContenidoActivo = resena.ContenidoActivo,
            Calificacion = calificacion,
            Comentario = comentario
        };

    private void AgregarError(DatabaseException ex)
    {
        var mensaje = ex.Numero switch
        {
            51010 or 2601 or 2627 => "Ya publicaste una reseña para este contenido. Puedes editarla en Mis reseñas.",
            51011 => "El contenido seleccionado no está disponible.",
            51012 => "Tu cuenta no está activa.",
            51013 => "Ingresa una calificación entera de 1 a 10 y un comentario de hasta 500 caracteres.",
            _ => "No fue posible guardar la reseña. Intenta de nuevo."
        };
        ModelState.AddModelError(string.Empty, mensaje);
    }
}
