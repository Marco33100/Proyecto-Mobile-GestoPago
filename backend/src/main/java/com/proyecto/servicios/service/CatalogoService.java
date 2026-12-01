package com.proyecto.servicios.service;

import com.proyecto.servicios.model.cliente.CatalogosRegistroResponse;
import com.proyecto.servicios.model.cliente.CodigoPostalResponse;

public interface CatalogoService {

    CatalogosRegistroResponse catalogosRegistro();

    /** Null si el codigo postal no existe. */
    CodigoPostalResponse codigoPostal(String cp);

    /** Lanza ClienteValidationException si algun valor no esta en su catalogo; nacionalidad null no se revisa. */
    void validarSeleccion(String nacionalidad, String pais, String ocupacion);
}
