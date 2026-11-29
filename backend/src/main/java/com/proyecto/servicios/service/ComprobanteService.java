package com.proyecto.servicios.service;

import com.proyecto.servicios.model.pago.PagoDtos.ComprobanteEnviado;
import com.proyecto.servicios.model.pago.PagoDtos.ConsultaRequest;

public interface ComprobanteService {
    /** Manda el comprobante de una compra exitosa propia al correo del cliente con sesion. */
    ComprobanteEnviado enviar(ConsultaRequest request);
}
