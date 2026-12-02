using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services;
using ResenasContenidoDigitalWeb.Services.Interfaces;

var crearAdministrador = args is ["crear-administrador-demo", _];
var builder = WebApplication.CreateBuilder(crearAdministrador ? [] : args);

SqlConnectionFactory conexiones;
try
{
    conexiones = new SqlConnectionFactory(builder.Configuration.GetConnectionString("DefaultConnection"));
}
catch (InvalidOperationException ex)
{
    Console.Error.WriteLine(ex.Message);
    Environment.ExitCode = 1;
    return;
}

// Una cookie de otra base local no debe identificar una cuenta con el mismo ID.
var destino = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(conexiones.Destino)));
builder.Services.AddDataProtection().SetApplicationName($"ResenasDigitales.{destino}");

builder.Services.AddControllersWithViews(options => options.Filters.Add(new AutoValidateAntiforgeryTokenAttribute()));
builder.Services.AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(options =>
    {
        options.LoginPath = "/Usuarios/Login";
        options.Cookie.Name = $"ResenasDigitales.Sesion.{destino[..16]}";
        options.Cookie.HttpOnly = true;
        options.Cookie.SameSite = SameSiteMode.Lax;
        options.Cookie.SecurePolicy = builder.Environment.IsDevelopment()
            ? CookieSecurePolicy.SameAsRequest
            : CookieSecurePolicy.Always;
        options.EventsType = typeof(SesionCookieEvents);
    });
builder.Services.AddAuthorization();

builder.Services.AddSingleton<IDbConnectionFactory>(conexiones);
builder.Services.AddScoped<IDataAccess, AdoNetDataAccess>();
builder.Services.AddScoped<UsuarioService>();
builder.Services.AddScoped<IUsuarioService>(services => services.GetRequiredService<UsuarioService>());
builder.Services.AddScoped<IPasswordHasher<string>, PasswordHasher<string>>();
builder.Services.AddScoped<SesionCookieEvents>();
builder.Services.AddScoped<IContenidoService, ContenidoService>();
builder.Services.AddScoped<IResenaService, ResenaService>();
builder.Services.AddScoped<IListaPersonalService, ListaPersonalService>();
builder.Services.AddScoped<IReporteService, ReporteService>();
builder.Services.AddScoped<IBitacoraService, BitacoraService>();

var app = builder.Build();

if (crearAdministrador)
{
    await using var scope = app.Services.CreateAsyncScope();
    var services = scope.ServiceProvider;
    if (!Regex.IsMatch(conexiones.BaseDatos, @"\AResenasDigitales_(Demo|Pruebas)(_[A-Za-z0-9]{1,32})?\z", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant))
    {
        Console.Error.WriteLine("El administrador solo se puede crear en una base aislada de demo o pruebas.");
        Environment.ExitCode = 1;
        return;
    }

    var model = new UsuarioCreateViewModel
    {
        NombreUsuario = "Administrador de demo",
        CorreoElectronico = args[1],
        Contrasena = await Console.In.ReadLineAsync() ?? string.Empty
    };
    if (!Validator.TryValidateObject(model, new ValidationContext(model), null, validateAllProperties: true))
    {
        Console.Error.WriteLine("Usa un correo válido y una contraseña de 12 a 128 caracteres.");
        Environment.ExitCode = 1;
        return;
    }

    try
    {
        if (await services.GetRequiredService<UsuarioService>().CrearAdministradorAsync(model))
        {
            Console.WriteLine("Administrador de demo creado.");
            return;
        }

        Console.Error.WriteLine("Ya existe una cuenta con ese correo. No se cambió su rol ni su contraseña.");
    }
    catch (ApplicationException)
    {
        Console.Error.WriteLine("No fue posible crear el administrador. Revisa la conexión y la preparación de la base.");
    }

    Environment.ExitCode = 1;
    return;
}

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error", createScopeForErrors: true);
    app.UseHsts();
    app.UseHttpsRedirection();
}

app.UseStaticFiles();
app.UseRouting();
app.UseAuthentication();
app.UseAuthorization();

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Home}/{action=Index}/{id?}");

app.Run();
