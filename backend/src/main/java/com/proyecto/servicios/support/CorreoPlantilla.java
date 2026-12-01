package com.proyecto.servicios.support;

/** Marco comun de los correos, con los colores de la app (theme.dart). */
public final class CorreoPlantilla {
    public static final String TINTA = "#173b2d";
    public static final String TINTA_SUAVE = "#58645a";
    public static final String PAPEL = "#f6f0e5";
    public static final String TARJETA = "background:#fffcf6;border:1px solid #d6ccba;border-radius:24px;";
    // shortcut: logo del sitio publicado (Gmail no muestra SVG ni data:); a configuracion si cambia el dominio.
    private static final String LOGO = "https://gestopago-web-va1r.onrender.com/icons/Icon-192.png";

    private CorreoPlantilla() {
    }

    /** Tablas y estilos en linea: Gmail ignora lo demas. {@code contenido} y {@code pie} llegan ya escapados. */
    public static String pagina(String titulo, String contenido, String pie) {
        return """
                <!doctype html><html lang="es"><head><meta charset="utf-8">
                <meta name="viewport" content="width=device-width,initial-scale=1"><title>%s</title></head>
                <body style="margin:0;background:%s">
                <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:%s;\
                font-family:Roboto,'Segoe UI',Arial,sans-serif;color:%s"><tr><td align="center" style="padding:32px 16px">
                <table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="max-width:560px">
                <tr><td align="center" style="padding-bottom:24px"><img src="%s" width="64" height="64" alt="" \
                style="display:block;border:0"><div style="padding-top:10px;font-size:28px;font-weight:700;\
                letter-spacing:-0.6px">Gestopago</div></td></tr>
                <tr><td>%s</td></tr>
                <tr><td align="center" style="padding-top:24px;font-size:13px;line-height:20px;color:%s">%s</td></tr>
                </table></td></tr></table></body></html>
                """.formatted(titulo, PAPEL, PAPEL, TINTA, LOGO, contenido, TINTA_SUAVE, pie);
    }
}
