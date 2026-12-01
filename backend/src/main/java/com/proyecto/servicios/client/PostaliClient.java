package com.proyecto.servicios.client;

import org.springframework.cloud.openfeign.FeignClient;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;

import java.util.List;

/** Codigos postales de SEPOMEX. API publica sin clave: https://postali.app/api */
@FeignClient(name = "postali", url = "https://postali.app")
public interface PostaliClient {

    @GetMapping("/api/v1/mx/cp/{cp}")
    Respuesta consultar(@PathVariable("cp") String cp);

    record Respuesta(String estado, String municipio, List<Asentamiento> asentamientos) { }
    record Asentamiento(String nombre) { }
}
