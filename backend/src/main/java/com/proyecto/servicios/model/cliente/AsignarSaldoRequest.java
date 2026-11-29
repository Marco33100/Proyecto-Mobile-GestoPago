package com.proyecto.servicios.model.cliente;

import com.proyecto.servicios.model.SolicitudJson;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.math.BigDecimal;
import java.util.UUID;
import static com.proyecto.servicios.support.CuentaDatos.*;

/** solicitudId identifica la asignacion: reenviarla por un fallo de red no suma dos veces. */
public record AsignarSaldoRequest(
        @NotNull(message = "La solicitud es obligatoria") UUID solicitudId,
        @NotBlank(message = "El numero de cuenta es obligatorio")
        @Pattern(regexp = NUMERO_CUENTA_REGEX, message = NUMERO_CUENTA_MENSAJE) String numeroCuenta,
        @NotNull(message = "El monto es obligatorio")
        @DecimalMin(value = "0.01", message = "El monto debe ser mayor que cero")
        @Digits(integer = 17, fraction = 2, message = "El monto admite hasta 17 enteros y 2 decimales") BigDecimal monto
) implements SolicitudJson { }
