using Microsoft.AspNetCore.Mvc;

namespace ResenasContenidoDigitalWeb.Controllers;

public class ConsultasController : Controller
{
    [AcceptVerbs("GET", "POST")]
    public IActionResult ResenasPorContenido(int? idContenido, int? id)
    {
        if (!ModelState.IsValid)
        {
            return BadRequest("El contenido seleccionado no es válido.");
        }

        var seleccionado = idContenido ?? id;
        return seleccionado.HasValue
            ? RedirectToAction("Detalle", "Catalogo", new { id = seleccionado.Value })
            : RedirectToAction("Index", "Catalogo");
    }
}
