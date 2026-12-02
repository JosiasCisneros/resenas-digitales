function Get-ConfiguracionLocal {
    param([switch]$Pruebas)

    $cadena = $env:ConnectionStrings__DefaultConnection
    if ([string]::IsNullOrWhiteSpace($cadena)) {
        throw 'Configura ConnectionStrings__DefaultConnection en esta sesión de PowerShell.'
    }

    try {
        $configuracion = [System.Data.SqlClient.SqlConnectionStringBuilder]::new($cadena)
    }
    catch {
        throw 'ConnectionStrings__DefaultConnection no tiene un formato válido para SQL Server.'
    }

    $prefijo = if ($Pruebas) { 'ResenasDigitales_Pruebas' } else { 'ResenasDigitales_Demo' }
    if ($configuracion.InitialCatalog -notmatch "\A$prefijo(?:_[A-Za-z0-9]{1,32})?\z") {
        throw "Indica $prefijo como base de datos, opcionalmente con un sufijo alfanumérico precedido de un guion bajo."
    }
    if ([string]::IsNullOrWhiteSpace($configuracion.DataSource) -or $configuracion.AttachDBFilename) {
        throw 'Indica una instancia de SQL Server y una base de datos por nombre, sin adjuntar archivos.'
    }

    return $configuracion
}
