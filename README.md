# Digital Content Reviews

An academic project by Josias Cisneros, evolved into a portfolio application with ASP.NET Core MVC, .NET 8, Razor, ADO.NET and SQL Server. The interface is in Spanish and supports light and dark themes.

## Features

- Public catalogue with title search, type/genre filters, pagination and content details.
- Registration and cookie authentication with hashed passwords and server-side role checks.
- One editable review per user and content, with an integer rating from 1 to 10.
- Transactional averages calculated from visible reviews only.
- Private lists with ownership checks, including for administrators.
- Administration of content, genres and regular accounts; review moderation, reports and audit logs.
- Deactivation preserves history. Saved inactive content remains identifiable and removable from lists.

## Run the local demo

Requirements: Windows, PowerShell 7.4 or later, a .NET SDK compatible with `net8.0`, the ASP.NET Core 8 runtime and a running SQL Server instance. Local database checks used SQL Server Express 2022. The preparation account needs permission to create an isolated database and apply its schema.

From the repository root, set the connection in the current PowerShell session. This example uses Windows authentication and local SQL Express; adjust the server name if yours differs. The certificate setting is for the local demo.

```powershell
$env:ConnectionStrings__DefaultConnection = 'Server=.\SQLEXPRESS;Database=ResenasDigitales_Demo;Integrated Security=True;TrustServerCertificate=True'
dotnet build .\ResenasContenidoDigitalWeb.sln
.\scripts\Preparar-Demo.ps1
.\scripts\Iniciar-Demo.ps1
```

Open [the local demo](http://127.0.0.1:5186). Browse **Catálogo**, register a **Usuario**, then use **Mis reseñas** and **Mis listas**. The startup script builds current source and runs in Development mode at this fixed address. Stop it with **Ctrl+C** before restarting after code changes. Set the connection again in each new terminal.

Preparation creates the database if missing, or applies pending migrations while preserving existing data. Accepted demo names are `ResenasDigitales_Demo`, optionally followed by an underscore and up to 32 alphanumeric characters.

### Create an administrator

There are no default passwords. Stop the app and run:

```powershell
.\scripts\Preparar-Demo.ps1 -CorreoAdministrador 'admin@example.test'
.\scripts\Iniciar-Demo.ps1
```

Supply a password of 12 to 128 characters through the hidden prompt or externally through `RESENAS_ADMIN_PASSWORD`. Use an unregistered email: existing accounts retain their roles and passwords. Sign in to access **Administración**.

### Sample data

The initial seed includes reference categories and one fictional content item. With an active regular user registered, optionally run:

```powershell
.\scripts\Cargar-EjemplosDemo.ps1 -CorreoUsuario 'reader@example.test'
```

Replace the email with the one you registered. If the app is running, use a second shell configured for the same database. The script adds fictional catalogue titles, a review and a private list; repeating it preserves existing reviews and lists.

### Optional academic data tools

These tools are separate from normal setup and are not required to run the app:

- `scripts/Importar-DatosAcademicos.ps1` diagnoses an existing local `BD_ResenasContenidoDigital` database; `-Aplicar` imports its catalogue and reviews into the prepared demo. It requires the same local SQL Express instance and matching collation. Historical authors become distinct, disabled fictional accounts. The original database and backup are not included.
- `database/demo/04_resenas_visuales.sql` completes a minimum of five visible reviews per content using those imported fictional authors. It requires that import and explicitly targets `ResenasDigitales_Demo`; it preserves existing reviews and recalculates averages.

Stop the app before these optional loads. A fresh clone does not contain the catalogue imported in the author's local database.

## Upgrade an existing demo

Stop the app, select the same isolated database and rerun `Preparar-Demo.ps1`. A fresh database receives `database/schema` and `database/seeds` once. The preparer then applies pending files from `database/migrations` in filename order. Each migration and its history entry commit together. Unknown histories stop preparation. The review migration also stops when it finds duplicate reviews or ratings outside 1 to 10. Resolve those rows explicitly before retrying. The original academic database and backup are separate. Their credentials and reversible password data stay there.

## Run the backend checks

For the four suites, configure the same variable with the database name `ResenasDigitales_Pruebas`. The SQL login must be able to create the isolated databases and observe blocking between test sessions in `sys.dm_exec_requests`. Run the entry points sequentially because they share loopback port 5187.

```powershell
$env:ConnectionStrings__DefaultConnection = 'Server=.\SQLEXPRESS;Database=ResenasDigitales_Pruebas;Integrated Security=True;TrustServerCertificate=True'
dotnet build .\ResenasContenidoDigitalWeb.sln
.\tests\01-BaseYAcceso.ps1
.\tests\02-Resenas.ps1
.\tests\03-Catalogo.ps1
.\tests\04-Listas.ps1
```

Switch the variable to `ResenasDigitales_Demo` for the integrated check.

```powershell
$env:ConnectionStrings__DefaultConnection = 'Server=.\SQLEXPRESS;Database=ResenasDigitales_Demo;Integrated Security=True;TrustServerCertificate=True'
.\tests\05-CierreBackend.ps1
```

This check creates a new isolated demo, runs the preparation and startup commands, checks the main flows and restarts the app once. It uses ports 5186 and 5188, so stop the local app first. Scripts stop their test servers and retain isolated databases. Helper scripts are invoked by the entry points; do not run them separately.

Coverage includes authentication, permissions, ownership, validation, migrations, review uniqueness, rollback, directed concurrency cases, private lists and persistence after restart.

## Project structure

```text
src/ResenasContenidoDigitalWeb/   MVC application, Razor views and static assets
database/schema/                 Initial tables and SQL operations
database/migrations/             Ordered schema and procedure changes
database/seeds/                  Minimal fictional seed data
database/demo/                   Optional demonstration data tools
scripts/                         Preparation, startup and optional data loading
tests/                           Targeted SQL Server and HTTP checks
docs/                            Architecture and design decisions
```

See [architecture and relationships](docs/ARQUITECTURA.md) for the data model, transaction boundaries and implementation decisions.

## Scope and limitations

The project retains its academic origin and SQL-focused architecture. Its evolution used an analyst/programmer AI-assisted workflow, with scoped changes, targeted checks and manual review by the author.

The frontend has been manually reviewed by the author. Backend checks cover the local environment; they are not a production deployment, load test or comprehensive accessibility audit. Bootstrap, Bootstrap Icons, Manrope and client-side validation assets load from external providers, so the complete visual experience requires internet access.

Password recovery, shared lists, followers and recommendations are outside this version's scope. Deployment and automated CI execution are not configured. Runtime connections and passwords must remain outside committed files.
