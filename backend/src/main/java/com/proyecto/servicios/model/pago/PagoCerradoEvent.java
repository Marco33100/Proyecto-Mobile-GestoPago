package com.proyecto.servicios.model.pago;

import java.util.UUID;

/** Un pago quedo aplicado o rechazado; ocurre una sola vez por pago. */
public record PagoCerradoEvent(UUID pagoId, UUID usuarioId) {
}
