namespace ResenasContenidoDigitalWeb.Data;

public sealed class DatabaseException(int numero)
    : ApplicationException("No fue posible completar la operación en la base de datos.")
{
    public int Numero { get; } = numero;
}
