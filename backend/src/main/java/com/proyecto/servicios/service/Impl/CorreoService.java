package com.proyecto.servicios.service.Impl;

import com.proyecto.servicios.client.BrevoClient;
import com.proyecto.servicios.model.pago.CorreoRequest;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.util.List;

/** Envia correos con Brevo. Al registrar sus errores, solo la clase: el mensaje puede traer la clave. */
@Component
public class CorreoService {
    private final BrevoClient brevo;
    private final String apiKey;
    private final String remitente;
    private final String nombreRemitente;

    @Autowired
    public CorreoService(BrevoClient brevo, @Value("${brevo.api-key:}") String apiKey,
                         @Value("${brevo.sender-email:}") String remitente,
                         @Value("${brevo.sender-name:}") String nombreRemitente) {
        this.brevo = brevo;
        this.apiKey = apiKey.trim();
        this.remitente = remitente.trim();
        this.nombreRemitente = nombreRemitente.trim();
    }

    public boolean configurado() {
        return !apiKey.isEmpty() && !remitente.isEmpty();
    }

    public void enviar(String destino, String asunto, String html) {
        brevo.enviar(apiKey, new CorreoRequest(new CorreoRequest.Remitente(nombreRemitente, remitente),
                List.of(new CorreoRequest.Destinatario(destino)), asunto, html));
    }
}
