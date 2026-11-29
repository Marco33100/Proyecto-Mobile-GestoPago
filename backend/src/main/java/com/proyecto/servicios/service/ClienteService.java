package com.proyecto.servicios.service;

import com.proyecto.servicios.model.cliente.ActualizarClienteRequest;
import com.proyecto.servicios.model.cliente.ClienteResponse;
import com.proyecto.servicios.model.cliente.PaginaResponse;
import com.proyecto.servicios.model.cliente.ConsultaClientesRequest;


public interface ClienteService {

    PaginaResponse<ClienteResponse> consultar(ConsultaClientesRequest request);

    ClienteResponse actualizar(Long id, ActualizarClienteRequest request);

    ClienteResponse desactivar(Long id);

    /** Devuelve el acceso al cliente; sus cuentas siguen inactivas hasta reactivarlas una por una. */
    ClienteResponse reactivar(Long id);

    /** Datos del cliente con sesion iniciada. */
    ClienteResponse consultarPropio();

    /** El cliente con sesion cambia solo contacto, domicilio, estado civil y empleo. */
    ClienteResponse actualizarPropio(com.proyecto.servicios.model.cliente.ActualizarMisDatosRequest datos);
}
