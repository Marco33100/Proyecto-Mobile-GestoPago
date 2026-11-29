package com.proyecto.servicios.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.client.BrevoClient;
import com.proyecto.servicios.config.LoginRateLimitProperties;
import com.proyecto.servicios.config.PagoProperties;
import com.proyecto.servicios.exception.PagoException;
import com.proyecto.servicios.exception.auth.LoginRateLimitException;
import com.proyecto.servicios.model.auth.AuthenticatedUser;
import com.proyecto.servicios.model.pago.CorreoRequest;
import com.proyecto.servicios.model.pago.PagoDtos.ConsultaRequest;
import com.proyecto.servicios.model.pago.PagoDtos.PagoResponse;
import com.proyecto.servicios.service.Impl.ComprobanteServiceImpl;
import com.proyecto.servicios.service.Impl.LoginAttemptLimiter;
import feign.Feign;
import feign.Response;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.cloud.openfeign.support.SpringMvcContract;
import org.springframework.http.HttpStatus;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@org.junit.jupiter.api.extension.ExtendWith(org.springframework.boot.test.system.OutputCaptureExtension.class)
class ComprobanteServiceImplTest {
    private final PagoService pagos = mock(PagoService.class);
    private final BrevoClient brevo = mock(BrevoClient.class);
    private final ConsultaRequest request = new ConsultaRequest(UUID.randomUUID());

    @BeforeEach
    void sesion() {
        SecurityContextHolder.getContext().setAuthentication(UsernamePasswordAuthenticationToken.authenticated(
                new AuthenticatedUser(UUID.randomUUID(), UUID.randomUUID(), "ana@example.com", "ana"), null,
                List.of(new SimpleGrantedAuthority("ROLE_CLIENTE"))));
    }

    @AfterEach
    void limpiar() { SecurityContextHolder.clearContext(); }

    @Test
    void mandaAlCorreoDeLaSesionConPinLeyendaYTextosEscapados() {
        when(pagos.consultar(request)).thenReturn(pago("APLICADO"));
        assertThat(servicio("clave").enviar(request).correo()).isEqualTo("ana@example.com");

        var correo = ArgumentCaptor.forClass(CorreoRequest.class);
        verify(brevo).enviar(eq("clave"), correo.capture());
        assertThat(correo.getValue().to()).containsExactly(new CorreoRequest.Destinatario("ana@example.com"));
        assertThat(correo.getValue().sender()).isEqualTo(new CorreoRequest.Remitente("Gestopago", "remitente@example.com"));
        assertThat(correo.getValue().htmlContent())
                .contains("Tarjeta &lt;b&gt;", "$1,250.50 MXN", "15/11/2026 10:32", "TX-1", "AUT-1", "9876-5432",
                        "Atención a clientes 800-000-0000", "•••• 0001", "el PIN esta pendiente")
                .doesNotContain("<b>", "00000000000000000001", "null");
        assertThat(correo.getValue().toString()).doesNotContain("9876");
    }

    @Test
    void soloCompraExitosaYNuncaSiLaConsultaFalla() {
        when(pagos.consultar(request)).thenReturn(pago("PENDIENTE"));
        assertEstado(HttpStatus.CONFLICT, servicio("clave"));
        when(pagos.consultar(request)).thenThrow(new PagoException(HttpStatus.NOT_FOUND, "Pago no disponible"));
        assertEstado(HttpStatus.NOT_FOUND, servicio("clave"));
        verifyNoInteractions(brevo);
    }

    @Test
    void sinClaveOConBrevoCaidoResponde503() {
        when(pagos.consultar(request)).thenReturn(pago("APLICADO"));
        assertEstado(HttpStatus.SERVICE_UNAVAILABLE, servicio(" "));
        verifyNoInteractions(brevo);
        doThrow(new IllegalStateException("Brevo respondio HTTP 401")).when(brevo).enviar(any(), any());
        assertEstado(HttpStatus.SERVICE_UNAVAILABLE, servicio("clave"));
    }

    @Test
    void elLogNuncaMuestraLaClaveAunqueElErrorLaIncluya(
            org.springframework.boot.test.system.CapturedOutput salida) {
        when(pagos.consultar(request)).thenReturn(pago("APLICADO"));
        doThrow(new IllegalArgumentException("invalid header value: clave-secreta")).when(brevo).enviar(any(), any());
        assertEstado(HttpStatus.SERVICE_UNAVAILABLE, servicio("clave-secreta"));
        assertThat(salida).contains("Comprobante no enviado").doesNotContain("clave-secreta");
    }

    @Test
    void porHttpUnaCompraNoExitosaExplicaElMotivo() throws Exception {
        when(pagos.consultar(request)).thenReturn(pago("PENDIENTE"));
        var mvc = org.springframework.test.web.servlet.setup.MockMvcBuilders.standaloneSetup(
                        new com.proyecto.servicios.controller.PagoController(pagos, mock(SegundoFactorService.class), servicio("clave")))
                .setControllerAdvice(new com.proyecto.servicios.controller.PagoExceptionHandler()).build();
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post("/api/pagos/comprobante")
                        .accept("application/json").contentType("application/json").content("{\"pagoId\":\"" + request.pagoId() + "\"}"))
                .andExpect(org.springframework.test.web.servlet.result.MockMvcResultMatchers.status().isConflict())
                .andExpect(org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath("mensaje")
                        .value("El comprobante solo se envia para compras exitosas."));
        verifyNoInteractions(brevo);
    }

    @Test
    void limitaLosEnviosPorUsuario() {
        when(pagos.consultar(request)).thenReturn(pago("APLICADO"));
        var servicio = servicio("clave");
        for (int i = 0; i < 5; i++) servicio.enviar(request);
        assertThatThrownBy(() -> servicio.enviar(request)).isInstanceOf(LoginRateLimitException.class);
        verify(brevo, times(5)).enviar(any(), any());
    }

    @Test
    void elClienteLlamaALaApiDeBrevoConLaClaveEnElEncabezado() throws Exception {
        var enviado = new AtomicReference<feign.Request>();
        var json = new ObjectMapper();
        BrevoClient cliente = Feign.builder().contract(new SpringMvcContract())
                .encoder((objeto, tipo, plantilla) -> {
                    try { plantilla.body(json.writeValueAsString(objeto)); }
                    catch (Exception exception) { throw new IllegalStateException(exception); }
                })
                .client((peticion, opciones) -> {
                    enviado.set(peticion);
                    return Response.builder().status(201).headers(Map.of()).request(peticion).build();
                }).target(BrevoClient.class, "https://api.brevo.com");
        cliente.enviar("clave", new CorreoRequest(new CorreoRequest.Remitente("N", "r@example.com"),
                List.of(new CorreoRequest.Destinatario("d@example.com")), "Asunto", "<p>x</p>"));
        assertThat(enviado.get().httpMethod().name()).isEqualTo("POST");
        assertThat(enviado.get().url()).isEqualTo("https://api.brevo.com/v3/smtp/email");
        assertThat(enviado.get().headers().get("api-key")).containsExactly("clave");
        assertThat(json.readTree(enviado.get().body())).isEqualTo(json.readTree("""
                {"sender":{"name":"N","email":"r@example.com"},"to":[{"email":"d@example.com"}],
                 "subject":"Asunto","htmlContent":"<p>x</p>"}"""));
    }

    private void assertEstado(HttpStatus estado, ComprobanteService servicio) {
        assertThatThrownBy(() -> servicio.enviar(request)).isInstanceOfSatisfying(PagoException.class,
                exception -> assertThat(exception.getStatus()).isEqualTo(estado));
    }

    private ComprobanteServiceImpl servicio(String clave) {
        return new ComprobanteServiceImpl(pagos, brevo, new LoginAttemptLimiter(new LoginRateLimitProperties()),
                new PagoProperties(), clave, "remitente@example.com", "Gestopago");
    }

    private PagoResponse pago(String estado) {
        return new PagoResponse(request.pagoId(), estado, "ABC123XYZ0", "00000000000000000001", "Tarjeta <b>",
                new BigDecimal("1250.50"), BigDecimal.ZERO, null, "TX-1", "AUT-1", "9876-5432",
                "Atención a clientes 800-000-0000", "Pago aplicado; el PIN esta pendiente", null, null, null, null, null, false,
                Instant.parse("2026-11-15T16:32:00Z"));
    }
}
