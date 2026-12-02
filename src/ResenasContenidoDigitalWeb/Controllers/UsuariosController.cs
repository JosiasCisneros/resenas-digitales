using System.Globalization;
using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Controllers;

public class UsuariosController(IUsuarioService usuarios) : Controller
{
    [AllowAnonymous]
    [HttpGet]
    public IActionResult Create() => View();

    [AllowAnonymous]
    [HttpPost]
    public async Task<IActionResult> Create(UsuarioCreateViewModel model)
    {
        if (!ModelState.IsValid)
        {
            return View(model);
        }

        try
        {
            if (await usuarios.RegistrarAsync(model))
            {
                TempData["SuccessMessage"] = "La cuenta fue registrada. Ya puedes iniciar sesión.";
                return RedirectToAction(nameof(Login));
            }

            ModelState.AddModelError(string.Empty, "Ya existe una cuenta con ese correo electrónico.");
        }
        catch (ApplicationException)
        {
            ModelState.AddModelError(string.Empty, "No fue posible registrar la cuenta. Intenta de nuevo.");
        }

        return View(model);
    }

    [AllowAnonymous]
    [HttpGet]
    public IActionResult Login(string? returnUrl) =>
        View(new LoginViewModel { ReturnUrl = Url.IsLocalUrl(returnUrl) ? returnUrl : null });

    [AllowAnonymous]
    [HttpPost]
    public async Task<IActionResult> Login(LoginViewModel model)
    {
        if (!Url.IsLocalUrl(model.ReturnUrl))
        {
            ModelState.Remove(nameof(model.ReturnUrl));
            model.ReturnUrl = null;
        }

        if (!ModelState.IsValid)
        {
            return View(model);
        }

        try
        {
            var cuenta = await usuarios.AutenticarAsync(model.CorreoElectronico, model.Contrasena);
            if (cuenta is null)
            {
                ModelState.AddModelError(string.Empty, "El correo o la contraseña no son válidos.");
                return View(model);
            }

            var identity = new ClaimsIdentity(
                [
                    new Claim(ClaimTypes.NameIdentifier, cuenta.IdUsuario.ToString(CultureInfo.InvariantCulture)),
                    new Claim(ClaimTypes.Name, cuenta.NombreUsuario),
                    new Claim(ClaimTypes.Role, cuenta.NombreRol)
                ],
                CookieAuthenticationDefaults.AuthenticationScheme);
            await HttpContext.SignInAsync(new ClaimsPrincipal(identity));

            return model.ReturnUrl is { } destino
                ? LocalRedirect(destino)
                : RedirectToAction("Index", "Home");
        }
        catch (ApplicationException)
        {
            ModelState.AddModelError(string.Empty, "No fue posible iniciar sesión. Intenta de nuevo.");
            return View(model);
        }
    }

    [Authorize]
    [HttpPost]
    public async Task<IActionResult> Logout()
    {
        await HttpContext.SignOutAsync();
        return RedirectToAction("Index", "Home");
    }
}
