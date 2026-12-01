package com.proyecto.servicios.service.Impl;

import com.proyecto.servicios.client.BrevoClient;
import com.proyecto.servicios.config.PagoProperties;
import com.proyecto.servicios.model.pago.CorreoRequest;
import com.proyecto.servicios.model.pago.PagoCerradoEvent;
import com.proyecto.servicios.model.pago.PagoDtos.PagoResponse;
import com.proyecto.servicios.repositorys.sf.UserRepository;
import com.proyecto.servicios.support.CorreoPlantilla;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionalEventListener;
import org.springframework.web.util.HtmlUtils;

import java.math.BigDecimal;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;

/** Manda el ticket al correo del cliente cuando su pago queda aplicado o rechazado. */
@Slf4j
@Component
@ConditionalOnProperty(name = "app.database.enabled", havingValue = "true")
public class ComprobanteListener {
    private static final DateTimeFormatter FECHA = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm");
    private record Ticket(String titulo, String descripcion, String icono, String fondo, String borde, String color) { }
    private final PagoLedger pagos;
    private final UserRepository usuarios;
    private final BrevoClient brevo;
    private final PagoProperties properties;
    private final String apiKey;
    private final String remitente;
    private final String nombreRemitente;

    @Autowired
    public ComprobanteListener(PagoLedger pagos, UserRepository usuarios, BrevoClient brevo,
                               PagoProperties properties, @Value("${brevo.api-key:}") String apiKey,
                               @Value("${brevo.sender-email:}") String remitente,
                               @Value("${brevo.sender-name:}") String nombreRemitente) {
        this.pagos = pagos;
        this.usuarios = usuarios;
        this.brevo = brevo;
        this.properties = properties;
        this.apiKey = apiKey.trim();
        this.remitente = remitente.trim();
        this.nombreRemitente = nombreRemitente.trim();
    }

    // shortcut: sin cola persistente ni reintentos; si Brevo falla o el servidor se apaga, ese correo se pierde.
    // Guardar los envios en una tabla si se exige la entrega.
    @Async("correoExecutor")
    @TransactionalEventListener
    public void enviar(PagoCerradoEvent evento) {
        if (apiKey.isEmpty() || remitente.isEmpty()) {
            log.warn("Comprobante no enviado: falta configurar BREVO_API_KEY o BREVO_SENDER_EMAIL");
            return;
        }
        try {
            String correo = usuarios.findById(evento.usuarioId()).orElseThrow().getEmail();
            PagoResponse pago = pagos.consultar(evento.pagoId(), evento.usuarioId());
            Ticket ticket = ticket("APLICADO".equals(pago.estado()));
            brevo.enviar(apiKey, new CorreoRequest(new CorreoRequest.Remitente(nombreRemitente, remitente),
                    List.of(new CorreoRequest.Destinatario(correo)), ticket.titulo(), html(pago, ticket)));
        } catch (RuntimeException exception) {
            // Solo la clase: un error de encabezado invalido puede traer la clave en su mensaje.
            log.warn("Comprobante no enviado: {}", exception.getClass().getSimpleName());
        }
    }

    /** Mismos textos y colores que el ticket de la app. */
    private static Ticket ticket(boolean aplicado) {
        return aplicado
                ? new Ticket("Compra exitosa", "Gestopago confirmó tu compra.",
                        "&#10003;", "#e6ebdd", "#acbaac", CorreoPlantilla.TINTA)
                : new Ticket("Compra rechazada", "Tu pago no se realizó.",
                        "&#10005;", "#f6e6df", "#d3b3ac", "#7a2f27");
    }

    private String html(PagoResponse pago, Ticket ticket) {
        String cuenta = pago.numeroCuenta();
        String total = pesos(pago.monto().add(pago.comisionCliente()));
        var filas = new StringBuilder();
        fila(filas, "Servicio", pago.concepto());
        fila(filas, "Cuenta", "•••• " + cuenta.substring(Math.max(0, cuenta.length() - 4)));
        fila(filas, "Importe", pesos(pago.monto()));
        fila(filas, "Comisión", pesos(pago.comisionCliente()));
        fila(filas, "Total", total);
        fila(filas, "Teléfono", pago.telefono());
        fila(filas, "Referencia", pago.referencia());
        fila(filas, "Saldo informado del servicio", pago.saldoReferencia() == null ? null : pesos(pago.saldoReferencia()));
        fila(filas, "Fecha y hora", FECHA.format(pago.fecha().atZone(ZoneId.of(properties.getZonaHoraria()))));
        fila(filas, "Transacción", pago.idTransaccion());
        fila(filas, "Autorización", pago.autorizacion() == null ? "Sin autorización" : pago.autorizacion());
        fila(filas, "UPC", pago.upc());
        fila(filas, "PIN de la tarjeta", pago.pin());
        fila(filas, "Leyenda", pago.leyenda());
        // El importe grande solo si se cobro, igual que en la app.
        String importe = "APLICADO".equals(pago.estado())
                ? "<div style=\"padding-top:4px;font-size:32px;line-height:40px;font-weight:700\">" + total + "</div>" : "";
        String contenido = """
                <div style="background:%s;border:1px solid %s;border-radius:24px;padding:20px;margin-bottom:16px">
                <div style="width:44px;height:44px;border-radius:22px;background:%s;color:#fffcf6;font-size:24px;\
                line-height:44px;text-align:center">%s</div>
                <div style="padding-top:12px;font-size:24px;line-height:32px;font-weight:700;color:%s">%s</div>%s
                <div style="padding-top:6px;font-size:15px;line-height:22px">%s</div>
                <div style="padding-top:12px;font-size:15px;line-height:22px">%s</div></div>
                <div style="%spadding:8px 18px"><table role="presentation" width="100%%" cellpadding="0" cellspacing="0">%s</table></div>
                """.formatted(ticket.fondo(), ticket.borde(), ticket.color(), ticket.icono(), ticket.color(),
                ticket.titulo(), importe, ticket.descripcion(), escapar(pago.aviso()), CorreoPlantilla.TARJETA, filas);
        String aviso = pago.pin() == null || pago.pin().isBlank() ? ""
                : "No compartas el PIN: quien lo tenga puede usarlo.<br>";
        return CorreoPlantilla.pagina(ticket.titulo(), contenido,
                aviso + "Recibes este correo por una compra hecha con tu cuenta de Gestopago.");
    }

    // Los textos vienen del proveedor o del cliente: siempre escapados.
    private static void fila(StringBuilder filas, String etiqueta, String valor) {
        if (valor == null || valor.isBlank()) return;
        String celda = "line-height:20px;vertical-align:top;" + (filas.isEmpty() ? "" : "border-top:1px solid #d6ccba;")
                + ("Total".equals(etiqueta) ? "font-weight:700;" : "");
        filas.append("<tr><td style=\"").append(celda).append("padding:14px 16px 14px 0;font-size:14px;white-space:nowrap;color:"
                        + CorreoPlantilla.TINTA_SUAVE + "\">").append(etiqueta)
                .append("</td><td align=\"right\" style=\"").append(celda)
                .append("padding:14px 0;font-size:15px;white-space:pre-line;word-break:break-word\">")
                .append(escapar(valor.trim())).append("</td></tr>");
    }

    private static String escapar(String texto) {
        return HtmlUtils.htmlEscape(texto, "UTF-8");
    }

    private static String pesos(BigDecimal monto) {
        return String.format(Locale.US, "$%,.2f MXN", monto);
    }
}
