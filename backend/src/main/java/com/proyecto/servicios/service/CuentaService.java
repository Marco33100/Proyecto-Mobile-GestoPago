package com.proyecto.servicios.service;

import com.proyecto.servicios.entity.sf.ClienteEntity;
import com.proyecto.servicios.entity.sf.CuentaEntity;
import com.proyecto.servicios.model.cliente.CuentaResponse;
import com.proyecto.servicios.model.cliente.PaginaResponse;
import com.proyecto.servicios.model.cliente.SaldoCuentaResponse;
import com.proyecto.servicios.model.cliente.ActualizarEstadoCuentaRequest;
import com.proyecto.servicios.model.cliente.AsignarSaldoRequest;

public interface CuentaService {

    CuentaEntity crearPara(ClienteEntity cliente);

    CuentaResponse consultarPorNumeroCuenta(String numeroCuenta);

    CuentaResponse desactivar(String numeroCuenta);

    CuentaResponse actualizarEstado(String numeroCuenta, ActualizarEstadoCuentaRequest request);

    /** Suma saldo a la cuenta y registra quien lo hizo, cuanto y cuando. */
    CuentaResponse asignarSaldo(AsignarSaldoRequest request);

    SaldoCuentaResponse consultarSaldo(String numeroCuenta);

    PaginaResponse<CuentaResponse> consultarPropias(int pagina, int tamanio);

    PaginaResponse<CuentaResponse> consultarActivas(int pagina, int tamanio);
}
