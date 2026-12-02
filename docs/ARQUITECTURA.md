# Arquitectura del backend

Un proyecto ASP.NET Core MVC en `net8.0`, con Razor, ADO.NET y `Microsoft.Data.SqlClient`. Los controladores validan la entrada y aplican las políticas de acceso. Los servicios consultan SQL Server con columnas explícitas y parámetros. Los procedimientos y las restricciones de SQL mantienen la integridad al escribir.

## Relaciones principales

```mermaid
erDiagram
    Rol ||--o{ Usuario : asigna
    Usuario ||--o{ Resena : escribe
    Contenido ||--o{ Resena : recibe
    Usuario ||--o{ ListaPersonal : posee
    ListaPersonal ||--o{ ListaDetalle : incluye
    Contenido ||--o{ ListaDetalle : referencia
    TipoContenido ||--o{ Contenido : tipifica
    ClasificacionEdad ||--o{ Contenido : clasifica
    Contenido ||--o{ ContenidoGenero : asocia
    Genero ||--o{ ContenidoGenero : categoriza
```

Las bitácoras de contenido y reseña conservan referencias históricas. La unicidad por usuario/contenido en `Resena` y por lista/contenido en `ListaDetalle` se aplica en SQL Server.

## Acceso y escrituras

Las cuentas nuevas usan `PasswordHasher` y cookies. Se consulta el estado de la cuenta al validar la sesión. Las pantallas públicas filtran contenido activo y reseñas visibles. Los reportes y las bitácoras requieren Administrador. El alcance de una lista depende exclusivamente de su propietario, también para Administrador.

Publicar, editar y moderar adquieren el mismo bloqueo por contenido antes de escribir la reseña y recalculan el promedio de reseñas visibles en la misma transacción. Desactivar contenido lo excluye del catálogo e impide reseñas nuevas. El autor conserva el acceso para editar la suya. Las listas conservan los elementos guardados y los marcan como no disponibles. Eliminar una lista borra sus detalles y conserva contenidos y reseñas.

## Consultas, índices y errores

El dashboard reutiliza un resultado por vista y el reporte de participación proyecta nombre y recuento. El catálogo ordena por título e ID. Su índice empieza por estado para recorrer las páginas activas en ese orden. El índice de listas empieza por propietario y sigue por nombre e ID, el orden del índice privado. Las restricciones de unicidad existentes y el índice de reseñas por contenido y visibilidad siguen cubriendo sus respectivos accesos.

La ruta de error de producción muestra un aviso genérico y funciona aunque falle la comprobación de la cookie. En el acceso ADO.NET se registra el código SQL sin texto de la excepción, valores ni datos de conexión. Una carga fallida del selector de reseñas muestra un mensaje distinto del catálogo vacío.

## Preparación y alcance de verificación

El preparador aplica esquema y semilla en una instalación nueva, registra las migraciones en `dbo.VersionBase` y aplica los cambios pendientes sobre un historial reconocido. La vinculación con la instancia se configura externamente. La carga opcional de ejemplos se limita a bases aisladas de demo y a una cuenta Usuario activa. El README reúne los comandos de preparación, inicio y prueba.

La verificación de cierre se limita al backend local. El README describe las comprobaciones disponibles y sus límites. La revisión visual del autor no equivale a una auditoría completa de accesibilidad.

## Interfaz y decisiones de alcance

Razor mantiene la navegación del servidor y Bootstrap aporta componentes comunes. CSS y JavaScript propios implementan temas claro/oscuro, navegación y visibilidad de contraseña, sin introducir una SPA ni otra API. La selección de tema se conserva en el navegador. Los formularios mantienen las validaciones y controles de servidor.

Se conserva un único proyecto MVC con ADO.NET para aprovechar la base académica y mostrar consultas, restricciones y transacciones SQL. Los cambios de esquema se aplican mediante los scripts versionados existentes, sin añadir un ORM ni capas que no necesita este alcance.

La instalación nueva contiene datos ficticios mínimos y puede ampliarse con el cargador de ejemplos. La importación académica y la carga adicional de reseñas son herramientas locales opcionales; el catálogo importado no forma parte de la distribución. Los autores importados son cuentas ficticias desactivadas, con credenciales nuevas no expuestas. Las instrucciones de ejecución están en el README.
