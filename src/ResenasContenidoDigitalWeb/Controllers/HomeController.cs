using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace ResenasContenidoDigitalWeb.Controllers;

public class HomeController : Controller
{
    public IActionResult Index() => View();

    [Route("/Home/Error")]
    [AllowAnonymous]
    [IgnoreAntiforgeryToken]
    [ResponseCache(Location = ResponseCacheLocation.None, NoStore = true)]
    public IActionResult Error()
    {
        Response.StatusCode = StatusCodes.Status500InternalServerError;
        return View();
    }
}
