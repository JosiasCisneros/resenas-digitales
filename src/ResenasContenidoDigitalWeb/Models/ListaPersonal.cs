namespace ResenasContenidoDigitalWeb.Models;

public sealed record ListaPersonal(int IdLista, string Nombre, bool Activa);
public sealed record EntradaLista(int IdDetalle, int IdContenido, string Titulo, bool Disponible);
public sealed record DetalleLista(ListaPersonal Lista, IReadOnlyList<EntradaLista> Entradas);
