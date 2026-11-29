package com.proyecto.servicios.model.pago;

import java.util.List;

/** Cuerpo de POST /v3/smtp/email de Brevo. */
public record CorreoRequest(Remitente sender, List<Destinatario> to, String subject, String htmlContent) {
    public record Remitente(String name, String email) { }
    public record Destinatario(String email) { }

    // El contenido lleva el PIN.
    @Override public String toString() { return "CorreoRequest[protegido]"; }
}
