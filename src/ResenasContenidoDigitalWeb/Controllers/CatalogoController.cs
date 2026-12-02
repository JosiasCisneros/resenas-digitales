using Microsoft.AspNetCore.Mvc;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Controllers;

public class CatalogoController(IContenidoService contenidos) : Controller
{
    private const int TamanoPagina = 10;

    [HttpGet]
    public async Task<IActionResult> Index([FromQuery] CatalogoFiltro filtro)
    {
        if (!ModelState.IsValid)
        {
            return BadRequest("La página o los filtros no son válidos.");
        }

        var opciones = await contenidos.ConsultarOpcionesAsync();
        if ((filtro.Tipo is int tipo && !opciones.Tipos.Any(o => o.Id == tipo)) ||
            (filtro.Genero is int genero && !opciones.Generos.Any(o => o.Id == genero)))
        {
            return BadRequest("El tipo o género seleccionado no existe.");
        }

        var pagina = await contenidos.BuscarAsync(filtro, TamanoPagina);
        return View(new CatalogoViewModel(
            filtro, opciones, pagina.Take(TamanoPagina).ToList(), pagina.Count > TamanoPagina && filtro.Pagina < 10000));
    }

    [HttpGet]
    public async Task<IActionResult> Detalle([FromRoute] int id)
    {
        var ficha = await contenidos.ConsultarFichaAsync(id);
        return ficha is null ? NotFound() : View(ficha);
    }
}
