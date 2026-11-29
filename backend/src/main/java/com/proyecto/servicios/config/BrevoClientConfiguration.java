package com.proyecto.servicios.config;

import feign.Logger;
import feign.Retryer;
import feign.codec.ErrorDecoder;
import lombok.extern.slf4j.Slf4j;
import org.springframework.context.annotation.Bean;

@Slf4j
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
        return (method, response) -> {
            log.warn("Brevo respondio HTTP {}", response.status());
            return new IllegalStateException("Brevo rechazo el correo");
        };
    }
}
