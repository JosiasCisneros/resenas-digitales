using System.Data;
using Microsoft.Data.SqlClient;

namespace ResenasContenidoDigitalWeb.Data;

public interface IDataAccess
{
    Task<DataTable> ExecuteQueryAsync(string sql, IEnumerable<SqlParameter>? parameters = null);
    Task<DataTable> ExecuteStoredProcedureAsync(string procedureName, IEnumerable<SqlParameter>? parameters = null);
    Task<int> ExecuteNonQueryStoredProcedureAsync(string procedureName, IEnumerable<SqlParameter>? parameters = null);
    Task<object?> ExecuteScalarAsync(string sql, IEnumerable<SqlParameter>? parameters = null);
}
