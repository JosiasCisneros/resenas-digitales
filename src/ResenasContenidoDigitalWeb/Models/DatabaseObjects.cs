namespace ResenasContenidoDigitalWeb.Models;

public static class DatabaseObjects
{
    public static class Tables
    {
        public const string Rol = "Rol";
        public const string Usuario = "Usuario";
        public const string TipoContenido = "TipoContenido";
        public const string ClasificacionEdad = "ClasificacionEdad";
        public const string Contenido = "Contenido";
        public const string Genero = "Genero";
        public const string ContenidoGenero = "ContenidoGenero";
        public const string Resena = "Resena";
        public const string ListaPersonal = "ListaPersonal";
        public const string ListaDetalle = "ListaDetalle";
        public const string BitacoraResena = "BitacoraResena";
        public const string BitacoraContenido = "BitacoraContenido";
    }

    public static class StoredProcedures
    {
        public const string InsertUsuario = "sp_InsertUsuario";
        public const string InsertContenido = "sp_InsertContenido";
        public const string InsertResena = "sp_InsertResena";
        public const string EditarResena = "sp_EditarResena";
        public const string InsertListaPersonal = "sp_InsertListaPersonal";
        public const string InsertContenidoALista = "sp_InsertContenidoALista";
        public const string ConsultarResenasPorContenido = "sp_ConsultarResenasPorContenido";
    }

    public static class Views
    {
        public const string ContenidosMejorCalificados = "VW_ContenidosMejorCalificados";
        public const string CantidadResenasPorContenido = "VW_CantidadResenasPorContenido";
        public const string UsuariosMasActivos = "VW_UsuariosMasActivos";
        public const string ContenidosPorGenero = "VW_ContenidosPorGenero";
    }
}
