package com.proyecto.servicios.service.Impl;

import com.proyecto.servicios.client.BrevoClient;
import com.proyecto.servicios.config.PagoProperties;
import com.proyecto.servicios.exception.PagoException;
import com.proyecto.servicios.model.pago.CorreoRequest;
import com.proyecto.servicios.model.pago.PagoDtos.ComprobanteEnviado;
import com.proyecto.servicios.model.pago.PagoDtos.ConsultaRequest;
import com.proyecto.servicios.model.pago.PagoDtos.PagoResponse;
import com.proyecto.servicios.service.ComprobanteService;
import com.proyecto.servicios.service.PagoService;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.stereotype.Service;
import org.springframework.web.util.HtmlUtils;

import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;

@Slf4j
@Service
@PreAuthorize("hasRole('CLIENTE')")
@ConditionalOnProperty(name = "app.database.enabled", havingValue = "true")
public class ComprobanteServiceImpl implements ComprobanteService {
    private static final DateTimeFormatter FECHA = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");
    private final PagoService pagos;
    private final BrevoClient brevo;
    private final LoginAttemptLimiter limiter;
    private final PagoProperties properties;
    private final String apiKey;
    private final String remitente;
    private final String nombreRemitente;

    @Autowired
    public ComprobanteServiceImpl(PagoService pagos, BrevoClient brevo, LoginAttemptLimiter limiter,
                                  PagoProperties properties, @Value("${brevo.api-key:}") String apiKey,
                                  @Value("${brevo.sender-email:}") String remitente,
                                  @Value("${brevo.sender-name:}") String nombreRemitente) {
        this.pagos = pagos;
        this.brevo = brevo;
        this.limiter = limiter;
        this.properties = properties;
        this.apiKey = apiKey.trim();
        this.remitente = remitente.trim();
        this.nombreRemitente = nombreRemitente.trim();
    }

    @Override
    public ComprobanteEnviado enviar(ConsultaRequest request) {
        var actor = PagoIdentidad.actual();
        // consultar ya exige que el pago sea del cliente.
        PagoResponse pago = pagos.consultar(request);
        if (!"APLICADO".equals(pago.estado())) {
            throw new PagoException(HttpStatus.CONFLICT, "El comprobante solo se envia para compras exitosas");
        }
        if (apiKey.isEmpty() || remitente.isEmpty()) {
            log.warn("Comprobante no enviado: falta configurar BREVO_API_KEY o BREVO_SENDER_EMAIL");
            throw new PagoException(HttpStatus.SERVICE_UNAVAILABLE, "Correo no configurado");
        }
        // shortcut: sin tope diario por cliente; agregarlo si alguien agota los 300 correos al dia de Brevo.
        limiter.checkAccount("comprobante:" + actor.userId());
        try {
            brevo.enviar(apiKey, new CorreoRequest(new CorreoRequest.Remitente(nombreRemitente, remitente),
                    List.of(new CorreoRequest.Destinatario(actor.email())),
                    "Comprobante de tu compra", html(pago)));
        } catch (RuntimeException exception) {
            // Solo la clase: un error de encabezado invalido puede traer la clave en su mensaje.
            log.warn("Comprobante no enviado: {}", exception.getClass().getSimpleName());
            throw new PagoException(HttpStatus.SERVICE_UNAVAILABLE, "Correo no disponible");
        }
        return new ComprobanteEnviado(actor.email());
    }

    private String html(PagoResponse pago) {
        String cuenta = pago.numeroCuenta();
        var filas = new StringBuilder();
        fila(filas, "Producto", pago.concepto());
        fila(filas, "Importe", String.format(Locale.US, "$%,.2f MXN", pago.monto()));
        fila(filas, "Fecha y hora", FECHA.format(pago.fecha().atZone(ZoneId.of(properties.getZonaHoraria()))));
        fila(filas, "Transacción", pago.idTransaccion());
        fila(filas, "Autorización", pago.autorizacion());
        fila(filas, "Folio interno", pago.upc());
        fila(filas, "Cuenta", "•••• " + cuenta.substring(Math.max(0, cuenta.length() - 4)));
        fila(filas, "Teléfono", pago.telefono());
        fila(filas, "Referencia", pago.referencia());
        fila(filas, "PIN", pago.pin());
        fila(filas, "Soporte", pago.leyenda());
        return "<div style=\"font-family:Arial,sans-serif;max-width:560px;color:#173d2c\">"
                + "<h2>Compra exitosa</h2><table style=\"width:100%;border-collapse:collapse\">" + filas
                + "</table><p>" + HtmlUtils.htmlEscape(pago.aviso(), "UTF-8") + "</p>"
                + "<p style=\"color:#5f6b63;font-size:13px\">"
                + "Si incluye un PIN, no lo compartas: quien lo tenga puede usarlo.</p></div>";
    }

    // Los textos vienen del proveedor o del cliente: siempre escapados.
    private void fila(StringBuilder filas, String etiqueta, String valor) {
        if (valor == null || valor.isBlank()) return;
        filas.append("<tr><td style=\"padding:8px 12px 8px 0;color:#5f6b63;vertical-align:top\">").append(etiqueta)
                .append("</td><td style=\"padding:8px 0;white-space:pre-line\">")
                .append(HtmlUtils.htmlEscape(valor.trim(), "UTF-8")).append("</td></tr>");
    }
}
