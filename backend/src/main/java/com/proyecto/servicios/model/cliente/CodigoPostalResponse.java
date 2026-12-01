package com.proyecto.servicios.model.cliente;

import java.util.List;

public record CodigoPostalResponse(String estado, String municipio, List<String> colonias) {
}
