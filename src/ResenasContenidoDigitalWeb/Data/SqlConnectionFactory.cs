using Microsoft.Data.SqlClient;

namespace ResenasContenidoDigitalWeb.Data;

public sealed class SqlConnectionFactory : IDbConnectionFactory
{
    private readonly string _cadena;
    public string BaseDatos { get; }
    public string Destino { get; }

    public SqlConnectionFactory(string? cadena)
    {
        if (string.IsNullOrWhiteSpace(cadena))
        {
            throw new InvalidOperationException("Configura la variable de entorno ConnectionStrings__DefaultConnection.");
        }

        SqlConnectionStringBuilder configuracion;
        try
        {
            configuracion = new SqlConnectionStringBuilder(cadena);
        }
        catch (ArgumentException)
        {
            throw new InvalidOperationException("ConnectionStrings__DefaultConnection no tiene un formato válido para SQL Server.");
        }

        if (string.IsNullOrWhiteSpace(configuracion.DataSource) ||
            string.IsNullOrWhiteSpace(configuracion.InitialCatalog) ||
            !string.IsNullOrWhiteSpace(configuracion.AttachDBFilename) ||
            configuracion.InitialCatalog.Trim().Equals("BD_ResenasContenidoDigital", StringComparison.OrdinalIgnoreCase))
        {
            throw new InvalidOperationException("Configura una instancia y una base aislada de la base académica.");
        }

        _cadena = configuracion.ConnectionString;
        BaseDatos = configuracion.InitialCatalog;
        Destino = $"{configuracion.DataSource}:{BaseDatos}".ToUpperInvariant();
    }

    public SqlConnection CreateConnection() => new(_cadena);
}
