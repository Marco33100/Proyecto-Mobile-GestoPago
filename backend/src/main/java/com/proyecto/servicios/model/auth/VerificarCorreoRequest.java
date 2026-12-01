package com.proyecto.servicios.model.auth;

import com.proyecto.servicios.model.SolicitudJson;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Codigo de 6 digitos que llego al correo, con el desafio que devolvio el paso de la contrasena. */
public record VerificarCorreoRequest(
        @NotBlank @Size(max = 2048) String desafio,
        @NotNull @Pattern(regexp = "\\d{6}", message = "El codigo debe tener seis digitos") String codigo
) implements SolicitudJson {
    @Override
    public String toString() {
        return "VerificarCorreoRequest[protegido]";
    }
}
