package com.proyecto.servicios.controller;

import com.proyecto.servicios.model.GenericResponse;
import com.proyecto.servicios.model.cliente.CatalogosRegistroResponse;
import com.proyecto.servicios.model.cliente.CodigoPostalResponse;
import com.proyecto.servicios.service.CatalogoService;
import com.proyecto.servicios.service.Impl.LoginAttemptLimiter;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping(value = "/api/catalogos", produces = MediaType.APPLICATION_JSON_VALUE)
@Tag(name = "Catalogos", description = "Opciones de los campos de lista del registro de clientes")
@ConditionalOnProperty(name = "app.database.enabled", havingValue = "true")
public class CatalogoController {

    private final CatalogoService catalogoService;
    private final LoginAttemptLimiter limiter;

    @Autowired
    public CatalogoController(CatalogoService catalogoService, LoginAttemptLimiter limiter) {
        this.catalogoService = catalogoService;
        this.limiter = limiter;
    }

    @GetMapping("/registro")
    @Operation(summary = "Paises, nacionalidades y ocupaciones para el registro",
            description = "Publico: lo usa el registro propio antes de iniciar sesion.")
    public ResponseEntity<GenericResponse<CatalogosRegistroResponse>> registro() {
        return ResponseEntity.ok(GenericResponse.exito("Catalogos consultados correctamente",
                catalogoService.catalogosRegistro()));
    }

    @GetMapping("/codigo-postal/{cp:\\d{5}}")
    @Operation(summary = "Estado, municipio y colonias de un codigo postal de Mexico",
            description = "Publico. codigo 0 si no existe; 429 con mas de 30 consultas por minuto; "
                    + "503 si el servicio de codigos postales no responde.")
    public ResponseEntity<GenericResponse<CodigoPostalResponse>> codigoPostal(@PathVariable("cp") String cp,
                                                                              HttpServletRequest request) {
        // Publico y consulta a un tercero: limite propio por IP, aparte del de inicio de sesion.
        limiter.checkAddress("cp:" + request.getRemoteAddr());
        var datos = catalogoService.codigoPostal(cp);
        return ResponseEntity.ok(GenericResponse.consulta("Codigo postal consultado", datos, datos != null));
    }
}
