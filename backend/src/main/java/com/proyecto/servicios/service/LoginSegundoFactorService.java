package com.proyecto.servicios.service;

import com.proyecto.servicios.entity.sf.PlataformaSesion;
import com.proyecto.servicios.model.auth.LoginDesafioResponse;
import com.proyecto.servicios.model.auth.LoginRequest;
import com.proyecto.servicios.model.auth.LoginResponse;
import com.proyecto.servicios.model.auth.VerificarCorreoRequest;
import com.proyecto.servicios.model.auth.VerificarLoginRequest;

/** Inicio de sesion en dos pasos: contrasena y codigo del autenticador (TOTP). */
public interface LoginSegundoFactorService {
    /**
     * Verifica la contrasena y entrega un desafio; si no hay autenticador, su configuracion. Con el correo
     * sin confirmar, manda un codigo y el desafio solo sirve para {@link #verificarCorreo}.
     */
    LoginDesafioResponse iniciar(LoginRequest request);

    /** Confirma el correo con el codigo recibido y entrega el desafio del segundo factor. */
    LoginDesafioResponse verificarCorreo(VerificarCorreoRequest request);

    /**
     * Verifica el codigo del autenticador (o de recuperacion) y emite la sesion para la plataforma.
     * Si hay otra sesion abierta y no se confirmo cerrarla, lanza SesionActivaException sin consumir el codigo.
     */
    LoginResponse verificar(VerificarLoginRequest request, PlataformaSesion plataforma);
}
