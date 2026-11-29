package com.proyecto.servicios.client;

import com.proyecto.servicios.config.BrevoClientConfiguration;
import com.proyecto.servicios.model.pago.CorreoRequest;
import org.springframework.cloud.openfeign.FeignClient;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;

/** Correo por API HTTPS: Render bloquea los puertos SMTP en el plan gratuito. */
@FeignClient(name = "brevo", url = "https://api.brevo.com", configuration = BrevoClientConfiguration.class)
public interface BrevoClient {

    @PostMapping(value = "/v3/smtp/email", consumes = "application/json")
    void enviar(@RequestHeader("api-key") String apiKey, @RequestBody CorreoRequest correo);
}
