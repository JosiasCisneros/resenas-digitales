using System.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Controllers;

[Authorize(Roles = Cuenta.RolAdministrador)]
public class BitacorasController(IBitacoraService bitacoras) : Controller
{
    [HttpGet]
    public async Task<IActionResult> Index() => View(new BitacorasDashboardViewModel
    {
        BitacoraResena = MapearBitacora(await bitacoras.ConsultarBitacoraResenaAsync(), "IdResena"),
        BitacoraContenido = MapearBitacora(await bitacoras.ConsultarBitacoraContenidoAsync(), "IdContenido")
    });

    private static List<BitacoraItemViewModel> MapearBitacora(DataTable tabla, string referencia) =>
        tabla.Rows.Cast<DataRow>().Select(fila => new BitacoraItemViewModel
        {
            IdReferencia = Convert.ToString(fila[referencia]) ?? string.Empty,
            Accion = fila.Field<string>("Accion")!,
            FechaAccion = Convert.ToString(fila["FechaAccion"]) ?? string.Empty,
            UsuarioSistema = fila.Field<string>("UsuarioSistema")!,
            ValorAnterior = fila.Field<string>("ValorAnterior") ?? string.Empty,
            ValorNuevo = fila.Field<string>("ValorNuevo") ?? string.Empty
        }).ToList();
}
