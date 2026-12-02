using System.Data;
using Microsoft.Data.SqlClient;

namespace ResenasContenidoDigitalWeb.Data;

public static class SqlParameterHelper
{
    public static SqlParameter Create(string name, object? value, SqlDbType? sqlDbType = null)
    {
        var parameter = new SqlParameter(name, value ?? DBNull.Value);

        if (sqlDbType.HasValue)
        {
            parameter.SqlDbType = sqlDbType.Value;
        }

        return parameter;
    }
}
