package com.proyecto.servicios.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.proyecto.servicios.client.BrevoClient;
import com.proyecto.servicios.config.PagoProperties;
import com.proyecto.servicios.entity.sf.PagoEntity;
import com.proyecto.servicios.entity.sf.UserEntity;
import com.proyecto.servicios.exception.PagoException;
import com.proyecto.servicios.model.pago.CorreoRequest;
import com.proyecto.servicios.model.pago.PagoCerradoEvent;
import com.proyecto.servicios.model.pago.PagoDtos.PagoResponse;
import com.proyecto.servicios.repositorys.sf.UserRepository;
import com.proyecto.servicios.service.Impl.ComprobanteListener;
import com.proyecto.servicios.service.Impl.CorreoService;
import com.proyecto.servicios.service.Impl.PagoLedger;
import feign.Feign;
import feign.Response;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.cloud.openfeign.support.SpringMvcContract;
import org.springframework.data.domain.AbstractAggregateRoot;
import org.springframework.http.HttpStatus;
import org.springframework.test.util.ReflectionTestUtils;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatNoException;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@ExtendWith(OutputCaptureExtension.class)
class ComprobanteListenerTest {
    private final PagoLedger pagos = mock(PagoLedger.class);
    private final UserRepository usuarios = mock(UserRepository.class);
    private final BrevoClient brevo = mock(BrevoClient.class);
    private final PagoCerradoEvent evento = new PagoCerradoEvent(UUID.randomUUID(), UUID.randomUUID());

    @BeforeEach
    void cliente() {
        var usuario = mock(UserEntity.class);
        when(usuario.getEmail()).thenReturn("ana@example.com");
        when(usuarios.findById(evento.usuarioId())).thenReturn(Optional.of(usuario));
    }

    @Test
    void compraExitosaVaAlCorreoDelDuenoConPinLeyendaYTextosEscapados() {
        responde(pago("APLICADO", "AUT-1", "9876-5432", "Atención a clientes 800-000-0000"));
        listener("clave").enviar(evento);

        var correo = enviado();
        assertThat(correo.to()).containsExactly(new CorreoRequest.Destinatario("ana@example.com"));
        assertThat(correo.sender()).isEqualTo(new CorreoRequest.Remitente("Gestopago", "remitente@example.com"));
        assertThat(correo.subject()).isEqualTo("Compra exitosa");
        assertThat(correo.htmlContent())
                .contains("Tarjeta &lt;b&gt;", "$1,250.50 MXN", "15/11/2026 10:32", "TX-1", "AUT-1", "ABC123XYZ0", "9876-5432",
                        "Atención a clientes 800-000-0000", "•••• 0001", "el PIN esta pendiente")
                .contains("UPC", "Leyenda", "Total", "font-size:32px", "No compartas el PIN")
                .doesNotContain("<b>", "00000000000000000001", "null", "%s", "%%");
        assertThat(correo.toString()).doesNotContain("9876");
    }

    @Test
    void compraRechazadaVaIgualQueElTicketSinImporteCobradoNiAvisoDePin() {
        responde(pago("RECHAZADO", null, null, "Soporte 800"));
        listener("clave").enviar(evento);
        assertThat(enviado().subject()).isEqualTo("Compra rechazada");
        assertThat(enviado().htmlContent())
                .contains("Compra rechazada", "$1,250.50 MXN", "UPC", "ABC123XYZ0", "Sin autorización", "Leyenda", "Soporte 800")
                .doesNotContain("Compra exitosa", "font-size:32px", "PIN de la tarjeta", "No compartas el PIN", "null");
    }

    @Test
    void sinConfiguracionOConFallasNoSeEnviaNiAfectaElPago(CapturedOutput salida) {
        listener(" ").enviar(evento);
        verifyNoInteractions(brevo);

        when(pagos.consultar(any(), any())).thenThrow(new PagoException(HttpStatus.NOT_FOUND, "Pago no disponible"));
        assertThatNoException().isThrownBy(() -> listener("clave").enviar(evento));
        verifyNoInteractions(brevo);

        org.mockito.Mockito.reset(pagos);
        responde(pago("APLICADO", "AUT-1", null, null));
        doThrow(new IllegalArgumentException("invalid header value: clave-secreta")).when(brevo).enviar(any(), any());
        assertThatNoException().isThrownBy(() -> listener("clave-secreta").enviar(evento));
        assertThat(salida).contains("Comprobante no enviado").doesNotContain("clave-secreta");
    }

    @Test
    void elPagoAvisaUnaVezAlCerrarseYNoAntes() {
        var pago = new PagoEntity();
        pago.setId(evento.pagoId());
        pago.setUsuarioId(evento.usuarioId());
        pago.setEstado(PagoEntity.Estado.PENDIENTE);
        assertThat(eventos(pago)).isEmpty();
        pago.cerrar(false, null, null);
        assertThat(eventos(pago)).hasSize(1).first().isEqualTo(evento);
    }

    private static Collection<?> eventos(PagoEntity pago) {
        return (Collection<?>) ReflectionTestUtils.invokeMethod(pago, AbstractAggregateRoot.class, "domainEvents");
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

    private void responde(PagoResponse pago) {
        when(pagos.consultar(evento.pagoId(), evento.usuarioId())).thenReturn(pago);
    }

    private CorreoRequest enviado() {
        var correo = ArgumentCaptor.forClass(CorreoRequest.class);
        verify(brevo).enviar(eq("clave"), correo.capture());
        return correo.getValue();
    }

    private ComprobanteListener listener(String clave) {
        return new ComprobanteListener(pagos, usuarios,
                new CorreoService(brevo, clave, "remitente@example.com", "Gestopago"), new PagoProperties());
    }

    private PagoResponse pago(String estado, String autorizacion, String pin, String leyenda) {
        return new PagoResponse(evento.pagoId(), estado, "ABC123XYZ0", "00000000000000000001", "Tarjeta <b>",
                new BigDecimal("1250.50"), BigDecimal.ZERO, null, autorizacion == null ? null : "TX-1", autorizacion, pin,
                leyenda, "Pago aplicado; el PIN esta pendiente", null, null, null, null, null, false,
                Instant.parse("2026-11-15T16:32:00Z"));
    }
}
