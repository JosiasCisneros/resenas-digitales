using Microsoft.Data.SqlClient;

namespace ResenasContenidoDigitalWeb.Data;

public interface IDbConnectionFactory
{
    SqlConnection CreateConnection();
}
