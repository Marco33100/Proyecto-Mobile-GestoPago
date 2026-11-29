package com.proyecto.servicios.config;

import feign.Logger;
import feign.Retryer;
import feign.codec.ErrorDecoder;
import org.springframework.context.annotation.Bean;

public class BrevoClientConfiguration {
    @Bean
    Retryer brevoRetryer() {
        // Reintentar tras un timeout podria mandar el correo dos veces.
        return Retryer.NEVER_RETRY;
    }

    @Bean
    Logger brevoLogger() {
        return new Logger.NoOpLogger();
    }

    @Bean
    ErrorDecoder brevoErrorDecoder() {
        // Sin cuerpo: la respuesta de Brevo puede repetir el correo del cliente.
        return (method, response) -> new IllegalStateException("Brevo respondio HTTP " + response.status());
    }
}
