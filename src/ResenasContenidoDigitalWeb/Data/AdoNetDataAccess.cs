using System.Data;
using Microsoft.Data.SqlClient;

namespace ResenasContenidoDigitalWeb.Data;

public class AdoNetDataAccess : IDataAccess
{
    private readonly IDbConnectionFactory _connectionFactory;
    private readonly ILogger<AdoNetDataAccess> _logger;

    public AdoNetDataAccess(
        IDbConnectionFactory connectionFactory,
        ILogger<AdoNetDataAccess> logger)
    {
        _connectionFactory = connectionFactory;
        _logger = logger;
    }

    public async Task<DataTable> ExecuteQueryAsync(string sql, IEnumerable<SqlParameter>? parameters = null)
    {
        return await ExecuteDataTableAsync(sql, CommandType.Text, parameters);
    }

    public async Task<DataTable> ExecuteStoredProcedureAsync(string procedureName, IEnumerable<SqlParameter>? parameters = null)
    {
        return await ExecuteDataTableAsync(procedureName, CommandType.StoredProcedure, parameters);
    }

    public async Task<int> ExecuteNonQueryStoredProcedureAsync(string procedureName, IEnumerable<SqlParameter>? parameters = null)
    {
        try
        {
            using var connection = _connectionFactory.CreateConnection();
            using var command = new SqlCommand(procedureName, connection)
            {
                CommandType = CommandType.StoredProcedure
            };

            AddParameters(command, parameters);

            await connection.OpenAsync();
            return await command.ExecuteNonQueryAsync();
        }
        catch (SqlException ex)
        {
            _logger.LogError("Falló una operación de SQL Server (código {Numero}).", ex.Number);
            throw new DatabaseException(ex.Number);
        }
    }

    public async Task<object?> ExecuteScalarAsync(string sql, IEnumerable<SqlParameter>? parameters = null)
    {
        try
        {
            using var connection = _connectionFactory.CreateConnection();
            using var command = new SqlCommand(sql, connection)
            {
                CommandType = CommandType.Text
            };

            AddParameters(command, parameters);

            await connection.OpenAsync();
            return await command.ExecuteScalarAsync();
        }
        catch (SqlException ex)
        {
            _logger.LogError("Falló una operación de SQL Server (código {Numero}).", ex.Number);
            throw new DatabaseException(ex.Number);
        }
    }

    private async Task<DataTable> ExecuteDataTableAsync(string commandText, CommandType commandType, IEnumerable<SqlParameter>? parameters = null)
    {
        try
        {
            using var connection = _connectionFactory.CreateConnection();
            using var command = new SqlCommand(commandText, connection)
            {
                CommandType = commandType
            };

            AddParameters(command, parameters);

            await connection.OpenAsync();

            using var reader = await command.ExecuteReaderAsync();
            var table = new DataTable();
            table.Load(reader);

            return table;
        }
        catch (SqlException ex)
        {
            _logger.LogError("Falló una operación de SQL Server (código {Numero}).", ex.Number);
            throw new DatabaseException(ex.Number);
        }
    }

    private static void AddParameters(SqlCommand command, IEnumerable<SqlParameter>? parameters)
    {
        if (parameters is null)
        {
            return;
        }

        foreach (var parameter in parameters)
        {
            command.Parameters.Add(parameter);
        }
    }
}
