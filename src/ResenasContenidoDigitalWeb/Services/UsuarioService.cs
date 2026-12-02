using System.Data;
using Microsoft.AspNetCore.Identity;
using ResenasContenidoDigitalWeb.Data;
using ResenasContenidoDigitalWeb.Models;
using ResenasContenidoDigitalWeb.Models.ViewModels;
using ResenasContenidoDigitalWeb.Services.Interfaces;

namespace ResenasContenidoDigitalWeb.Services;

public sealed class UsuarioService(IDataAccess dataAccess, IPasswordHasher<string> hasher) : IUsuarioService
{
    public Task<bool> RegistrarAsync(UsuarioCreateViewModel model) =>
        InsertarAsync(model, Cuenta.RolUsuario);

    internal Task<bool> CrearAdministradorAsync(UsuarioCreateViewModel model) =>
        InsertarAsync(model, Cuenta.RolAdministrador);

    private async Task<bool> InsertarAsync(UsuarioCreateViewModel model, string rol)
    {
        var correo = model.CorreoElectronico.Trim();
        var hash = hasher.HashPassword(correo, model.Contrasena);
        var table = await dataAccess.ExecuteStoredProcedureAsync(
            DatabaseObjects.StoredProcedures.InsertUsuario,
            [
                SqlParameterHelper.Create("@NombreUsuario", model.NombreUsuario.Trim(), SqlDbType.NVarChar),
                SqlParameterHelper.Create("@CorreoElectronico", correo, SqlDbType.NVarChar),
                SqlParameterHelper.Create("@ContrasenaHash", hash, SqlDbType.VarChar),
                SqlParameterHelper.Create("@NombreRol", rol, SqlDbType.VarChar)
            ]);
        return table.Rows[0].Field<bool>("Creado");
    }

    public async Task<Cuenta?> AutenticarAsync(string correo, string contrasena)
    {
        correo = correo.Trim();
        var table = await dataAccess.ExecuteQueryAsync("""
            SELECT u.IdUsuario, u.NombreUsuario, r.NombreRol, u.ContrasenaHash
            FROM dbo.Usuario u
            INNER JOIN dbo.Rol r ON r.IdRol = u.IdRol
            WHERE u.CorreoElectronico = @Correo AND u.EstadoActivo = 1
            """, [SqlParameterHelper.Create("@Correo", correo, SqlDbType.NVarChar)]);

        if (table.Rows.Count == 0)
        {
            return null;
        }

        var row = table.Rows[0];
        var resultado = hasher.VerifyHashedPassword(correo, row.Field<string>("ContrasenaHash")!, contrasena);
        return resultado == PasswordVerificationResult.Failed ? null : MapearCuenta(row);
    }

    public async Task<Cuenta?> ConsultarCuentaActivaAsync(int idUsuario)
    {
        var table = await dataAccess.ExecuteQueryAsync("""
            SELECT u.IdUsuario, u.NombreUsuario, r.NombreRol
            FROM dbo.Usuario u
            INNER JOIN dbo.Rol r ON r.IdRol = u.IdRol
            WHERE u.IdUsuario = @IdUsuario AND u.EstadoActivo = 1
            """, [SqlParameterHelper.Create("@IdUsuario", idUsuario, SqlDbType.Int)]);

        return table.Rows.Count == 0 ? null : MapearCuenta(table.Rows[0]);
    }

    public async Task<IReadOnlyList<UsuarioAdministrable>> ConsultarAdministrablesAsync()
    {
        var tabla = await dataAccess.ExecuteQueryAsync("""
            SELECT u.IdUsuario, u.NombreUsuario, u.CorreoElectronico, u.EstadoActivo
            FROM dbo.Usuario u
            JOIN dbo.Rol r ON r.IdRol = u.IdRol
            WHERE r.NombreRol = @Rol
            ORDER BY u.NombreUsuario, u.IdUsuario
            """, [SqlParameterHelper.Create("@Rol", Cuenta.RolUsuario, SqlDbType.VarChar)]);

        return tabla.Rows.Cast<DataRow>().Select(fila => new UsuarioAdministrable(
            fila.Field<int>("IdUsuario"), fila.Field<string>("NombreUsuario")!,
            fila.Field<string>("CorreoElectronico")!, fila.Field<bool>("EstadoActivo"))).ToList();
    }

    public async Task<bool> CambiarEstadoAsync(int id, bool activo) =>
        (int)(await dataAccess.ExecuteScalarAsync("""
            UPDATE u SET EstadoActivo = @Activo
            FROM dbo.Usuario u
            JOIN dbo.Rol r ON r.IdRol = u.IdRol
            WHERE u.IdUsuario = @Id AND r.NombreRol = @Rol;
            SELECT @@ROWCOUNT;
            """,
            [
                SqlParameterHelper.Create("@Id", id, SqlDbType.Int),
                SqlParameterHelper.Create("@Activo", activo, SqlDbType.Bit),
                SqlParameterHelper.Create("@Rol", Cuenta.RolUsuario, SqlDbType.VarChar)
            ]))! == 1;

    private static Cuenta MapearCuenta(DataRow row) =>
        new(row.Field<int>("IdUsuario"), row.Field<string>("NombreUsuario")!, row.Field<string>("NombreRol")!);
}
