namespace ResenasContenidoDigitalWeb.Models;

public sealed record ResenaPropia(
    int IdResena,
    string Titulo,
    int Calificacion,
    string Comentario,
    bool EstadoVisible,
    bool ContenidoActivo,
    decimal PromedioCalificacion);
