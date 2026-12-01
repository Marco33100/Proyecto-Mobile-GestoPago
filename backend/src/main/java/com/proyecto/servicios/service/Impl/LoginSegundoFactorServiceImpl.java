package com.proyecto.servicios.service.Impl;

import com.proyecto.servicios.entity.sf.PlataformaSesion;
import com.proyecto.servicios.entity.sf.SegundoFactorEntity;
import com.proyecto.servicios.exception.auth.SesionActivaException;
import com.proyecto.servicios.entity.sf.UserEntity;
import com.proyecto.servicios.exception.auth.AuthPersistenceException;
import com.proyecto.servicios.exception.auth.CodigoCorreoInvalidoException;
import com.proyecto.servicios.exception.auth.CodigoSegundoFactorInvalidoException;
import com.proyecto.servicios.exception.auth.CorreoNoEnviadoException;
import com.proyecto.servicios.exception.auth.SegundoFactorNoDisponibleException;
import com.proyecto.servicios.exception.auth.UsuarioInactivoException;
import com.proyecto.servicios.model.auth.LoginDesafioResponse;
import com.proyecto.servicios.model.auth.LoginRequest;
import com.proyecto.servicios.model.auth.LoginResponse;
import com.proyecto.servicios.model.auth.VerificarCorreoRequest;
import com.proyecto.servicios.model.auth.VerificarLoginRequest;
import com.proyecto.servicios.repositorys.sf.SegundoFactorRepository;
import com.proyecto.servicios.repositorys.sf.UserRepository;
import com.proyecto.servicios.service.AuthService;
import com.proyecto.servicios.service.JwtTokenService;
import com.proyecto.servicios.service.LoginSegundoFactorService;
import com.proyecto.servicios.support.CorreoPlantilla;
import io.jsonwebtoken.JwtException;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.dao.DataAccessException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

/**
 * Inicio de sesion con doble factor para clientes y ejecutivos.
 *
 * <p>Reutiliza el autenticador TOTP de pagos (un solo autenticador por usuario): mismos
 * secretos cifrados, codigos de recuperacion, limite de 5 intentos y bloqueo de 5 minutos.
 * Un usuario sin autenticador lo vincula durante el inicio de sesion; nadie entra sin el.
 */
@Slf4j
@Service
@ConditionalOnProperty(name = "app.database.enabled", havingValue = "true")
public class LoginSegundoFactorServiceImpl implements LoginSegundoFactorService {
    static final Duration VIGENCIA_DESAFIO = Duration.ofMinutes(5);
    static final Duration VIGENCIA_CORREO = Duration.ofMinutes(10);

    private final AuthService authService;
    private final UserRepository users;
    private final SegundoFactorRepository factors;
    private final TotpCodes codes;
    private final TotpSecrets secrets;
    private final TotpAuthorization authorization;
    private final JwtTokenService jwt;
    private final CorreoService correos;
    private final LoginAttemptLimiter limiter;
    private final TransactionTemplate tx;

    @Autowired
    public LoginSegundoFactorServiceImpl(AuthService authService, UserRepository users,
                                         SegundoFactorRepository factors, TotpCodes codes, TotpSecrets secrets,
                                         TotpAuthorization authorization, JwtTokenService jwt,
                                         CorreoService correos, LoginAttemptLimiter limiter,
                                         @Qualifier("sfTransactionManager") PlatformTransactionManager manager) {
        this.authService = authService;
        this.users = users;
        this.factors = factors;
        this.codes = codes;
        this.secrets = secrets;
        this.authorization = authorization;
        this.jwt = jwt;
        this.correos = correos;
        this.limiter = limiter;
        this.tx = new TransactionTemplate(manager);
    }

    @Override
    public LoginDesafioResponse iniciar(LoginRequest request) {
        requireSecrets();
        UserEntity user = authService.verificarCredenciales(request);
        // Sin Brevo configurado no hay como mandar el codigo: no se pide, o nadie nuevo podria entrar.
        if (!user.isEmailVerified() && correos.configurado()) {
            return desafioCorreo(user);
        }
        return desafioSegundoFactor(user);
    }

    private LoginDesafioResponse desafioCorreo(UserEntity user) {
        // shortcut: hasta 5 codigos cada 5 minutos por cuenta, sin tope diario; agregarlo si agotan los 300 de Brevo.
        limiter.checkAccount("correo-codigo:" + user.getId());
        var challenge = new JwtTokenService.LoginChallenge(user.getId(), UUID.randomUUID());
        try {
            correos.enviar(user.getEmail(), "Confirma tu correo en Gestopago",
                    htmlCodigo(jwt.emailCode(challenge, user.getEmail())));
        } catch (RuntimeException exception) {
            log.warn("Codigo de correo no enviado: {}", exception.getClass().getSimpleName());
            throw new CorreoNoEnviadoException();
        }
        var desafio = jwt.generateEmailChallenge(challenge.userId(), challenge.challengeId(), VIGENCIA_CORREO);
        return new LoginDesafioResponse(desafio.value(), false, desafio.expiresAt(), null, true);
    }

    private static String htmlCodigo(String codigo) {
        return CorreoPlantilla.pagina("Confirma tu correo", """
                <div style="%spadding:28px 20px;text-align:center">
                <div style="font-size:24px;line-height:32px;font-weight:700">Confirma tu correo</div>
                <div style="padding-top:8px;font-size:15px;line-height:22px">Escribe este código en Gestopago para entrar a tu cuenta.</div>
                <div style="margin:20px 0;padding:16px;background:#e7e7d8;border-radius:18px;font-size:36px;line-height:44px;\
                font-weight:700;letter-spacing:10px">%s</div>
                <div style="font-size:14px;line-height:20px;color:%s">Vence en %d minutos.</div></div>
                """.formatted(CorreoPlantilla.TARJETA, codigo, CorreoPlantilla.TINTA_SUAVE, VIGENCIA_CORREO.toMinutes()),
                "No compartas este código. Si no creaste una cuenta en Gestopago, ignora este correo.");
    }

    @Override
    public LoginDesafioResponse verificarCorreo(VerificarCorreoRequest request) {
        requireSecrets();
        JwtTokenService.LoginChallenge challenge;
        try {
            challenge = jwt.validateEmailChallenge(request.desafio());
        } catch (JwtException | IllegalArgumentException exception) {
            throw new CodigoCorreoInvalidoException();
        }
        limiter.checkAccount("correo-intento:" + challenge.userId());
        try {
            UserEntity user = tx.execute(status -> confirmarCorreo(challenge, request.codigo()));
            return desafioSegundoFactor(user);
        } catch (DataAccessException exception) {
            throw new AuthPersistenceException("El servicio de autenticacion no esta disponible", exception);
        }
    }

    private UserEntity confirmarCorreo(JwtTokenService.LoginChallenge challenge, String codigo) {
        UserEntity user = users.bloquearUsuarioDeSesion(challenge.userId()).orElseThrow(CodigoCorreoInvalidoException::new);
        if (!user.isEnabled() || (user.getCliente() != null && !user.getCliente().isActivo())) {
            throw new UsuarioInactivoException();
        }
        // Ligado al correo actual: si un ejecutivo lo cambio, el codigo anterior no confirma el nuevo. Un solo uso.
        boolean correcto = MessageDigest.isEqual(jwt.emailCode(challenge, user.getEmail()).getBytes(StandardCharsets.UTF_8),
                codigo.getBytes(StandardCharsets.UTF_8));
        if (!correcto || user.isEmailVerified()) {
            throw new CodigoCorreoInvalidoException();
        }
        user.verificarCorreo();
        return users.saveAndFlush(user);
    }

    private LoginDesafioResponse desafioSegundoFactor(UserEntity user) {
        UUID challengeId = UUID.randomUUID();
        try {
            LoginDesafioResponse.Configuracion configuracion = tx.execute(status -> {
                SegundoFactorEntity factor = factors.findById(user.getId()).orElseGet(SegundoFactorEntity::new);
                factor.setUsuarioId(user.getId());
                if (factor.getSecretoCifrado() != null) {
                    return null;
                }
                // Sin autenticador: secreto pendiente ligado a este desafio y con la misma vigencia.
                String secret = codes.newSecret();
                factor.setPendienteCifrado(secrets.encrypt(user.getId(), secret));
                factor.setSesionRegistro(challengeId);
                factor.setVenceEn(Instant.now().plus(VIGENCIA_DESAFIO));
                factors.saveAndFlush(factor);
                String label = URLEncoder.encode("Gestopago:" + user.getEmail(), StandardCharsets.UTF_8)
                        .replace("+", "%20");
                return new LoginDesafioResponse.Configuracion(secret, "otpauth://totp/" + label
                        + "?secret=" + secret + "&issuer=Gestopago&algorithm=SHA1&digits=6&period=30");
            });
            JwtTokenService.TokenResult desafio =
                    jwt.generateLoginChallenge(user.getId(), challengeId, VIGENCIA_DESAFIO);
            return new LoginDesafioResponse(desafio.value(), configuracion == null, desafio.expiresAt(),
                    configuracion, false);
        } catch (DataAccessException exception) {
            throw new AuthPersistenceException("El servicio de autenticacion no esta disponible", exception);
        }
    }

    @Override
    public LoginResponse verificar(VerificarLoginRequest request, PlataformaSesion plataforma) {
        requireSecrets();
        JwtTokenService.LoginChallenge challenge;
        try {
            challenge = jwt.validateLoginChallenge(request.desafio());
        } catch (JwtException | IllegalArgumentException exception) {
            throw new CodigoSegundoFactorInvalidoException();
        }
        boolean conCodigo = request.codigo() != null;
        boolean conRecuperacion = request.codigoRecuperacion() != null;
        if (conCodigo == conRecuperacion) {
            // Exactamente un metodo de verificacion.
            throw new CodigoSegundoFactorInvalidoException();
        }
        try {
            // Los fallos se devuelven fuera de la transaccion para conservar intentos y bloqueos.
            Resultado resultado = tx.execute(status -> verificarEnTransaccion(challenge, request));
            if (resultado == null) {
                throw new CodigoSegundoFactorInvalidoException();
            }
            LoginResponse sesion = authService.emitirSesion(resultado.user(), plataforma);
            return resultado.codigosRecuperacion() == null
                    ? sesion : sesion.conCodigosRecuperacion(resultado.codigosRecuperacion());
        } catch (DataAccessException exception) {
            throw new AuthPersistenceException("El servicio de autenticacion no esta disponible", exception);
        }
    }

    private Resultado verificarEnTransaccion(JwtTokenService.LoginChallenge challenge, VerificarLoginRequest request) {
        // El bloqueo del usuario serializa intentos concurrentes, tambien entre replicas.
        UserEntity user = users.bloquearUsuarioDeSesion(challenge.userId()).orElse(null);
        if (user == null) {
            return null;
        }
        if (!user.isEnabled() || (user.getCliente() != null && !user.getCliente().isActivo())) {
            throw new UsuarioInactivoException();
        }
        SegundoFactorEntity factor = factors.findById(user.getId()).orElse(null);
        if (factor == null) {
            return null;
        }
        authorization.checkLoginLock(factor);

        if (factor.getSecretoCifrado() != null) {
            if (authorization.accepts(factor, request.codigo(), request.codigoRecuperacion())) {
                exigirConfirmacionSiHaySesion(user, request);
            }
            boolean ok = request.codigoRecuperacion() != null
                    ? authorization.consumeRecovery(factor, request.codigoRecuperacion().toUpperCase(Locale.ROOT))
                    : authorization.consume(factor, request.codigo());
            return ok ? new Resultado(user, null) : null;
        }

        // Vinculacion: el secreto pendiente debe pertenecer a este desafio y seguir vigente.
        if (request.codigo() == null || factor.getPendienteCifrado() == null
                || !challenge.challengeId().equals(factor.getSesionRegistro())
                || factor.getVenceEn() == null || !Instant.now().isBefore(factor.getVenceEn())) {
            return null;
        }
        String secret = secrets.decrypt(user.getId(), factor.getPendienteCifrado());
        long step = codes.matchingStep(secret, request.codigo(), -1);
        if (step < 0) {
            authorization.failed(factor);
            return null;
        }
        exigirConfirmacionSiHaySesion(user, request);
        return new Resultado(user, authorization.activate(factor, secret, step));
    }

    /**
     * Con un codigo correcto y otra sesion abierta, pide confirmacion antes de reemplazarla.
     * Se lanza antes de consumir el codigo, asi que el mismo codigo sirve al confirmar.
     */
    private void exigirConfirmacionSiHaySesion(UserEntity user, VerificarLoginRequest request) {
        if (request.confirmaCerrarSesionAnterior()) {
            return;
        }
        authService.sesionActiva(user.getId()).ifPresent(sesion -> {
            throw new SesionActivaException(sesion);
        });
    }

    private void requireSecrets() {
        try {
            secrets.requireConfigured();
        } catch (IllegalStateException exception) {
            throw new SegundoFactorNoDisponibleException();
        }
    }

    private record Resultado(UserEntity user, List<String> codigosRecuperacion) {
    }
}
