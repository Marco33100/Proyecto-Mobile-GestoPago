package com.proyecto.servicios.service;

import com.proyecto.servicios.entity.sf.ClienteEntity;
import com.proyecto.servicios.entity.sf.CuentaEntity;
import com.proyecto.servicios.exception.cliente.CuentaPersistenceException;
import com.proyecto.servicios.exception.cliente.ClienteValidationException;
import com.proyecto.servicios.exception.cliente.CuentaNoEncontradaException;
import com.proyecto.servicios.mapper.ClienteResponseMapper;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.PageImpl;
import com.proyecto.servicios.repositorys.sf.CuentaRepository;
import com.proyecto.servicios.service.Impl.CuentaServiceImpl;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.dao.DataAccessResourceFailureException;

import java.math.BigDecimal;
import java.util.UUID;
import java.util.List;
import java.time.Instant;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.never;

@ExtendWith(MockitoExtension.class)
class CuentaServiceImplTest {

    @Mock
    private CuentaRepository cuentaRepository;

    @Mock
    private com.proyecto.servicios.repositorys.sf.AsignacionSaldoRepository asignacionRepository;

    @Mock
    private ClienteEntity cliente;

    private CuentaServiceImpl cuentaService;

    @BeforeEach
    void setUp() {
        org.springframework.security.core.context.SecurityContextHolder.getContext().setAuthentication(
                org.springframework.security.authentication.UsernamePasswordAuthenticationToken.authenticated(
                        "ejecutivo", null, List.of(new org.springframework.security.core.authority.SimpleGrantedAuthority("ROLE_EJECUTIVO"))));
        cuentaService = new CuentaServiceImpl(cuentaRepository, asignacionRepository,
                org.mapstruct.factory.Mappers.getMapper(ClienteResponseMapper.class));
    }

    @AfterEach
    void limpiarSesion() {
        org.springframework.security.core.context.SecurityContextHolder.clearContext();
    }

    @Test
    void debeCrearUnaCuentaActivaConSaldoCero() {
        when(cliente.isActivo()).thenReturn(true);
        when(cuentaRepository.saveAndFlush(any(CuentaEntity.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));

        CuentaEntity cuenta = cuentaService.crearPara(cliente);

        assertSame(cliente, cuenta.getCliente());
        assertEquals(BigDecimal.ZERO, cuenta.getSaldo());
        assertTrue(cuenta.isActiva());
        assertTrue(cuenta.getNumeroCuenta().matches("CTA-[0-9A-F]{20}"));
    }

    @Test
    void debeTraducirElErrorDePersistencia() {
        when(cliente.isActivo()).thenReturn(true);
        when(cliente.getId()).thenReturn(1L);
        when(cuentaRepository.saveAndFlush(any(CuentaEntity.class)))
                .thenThrow(new DataAccessResourceFailureException("PostgreSQL no disponible"));

        assertThrows(CuentaPersistenceException.class, () -> cuentaService.crearPara(cliente));
    }

    @Test
    void noCreaCuentaParaClienteInactivo() {
        assertThrows(ClienteValidationException.class, () -> cuentaService.crearPara(cliente));
    }

    @Test
    void desactivarSoloCambiaEstadoSinAlterarSaldoNiCliente() {
        CuentaEntity cuenta = new CuentaEntity(UUID.randomUUID(), cliente,
                "CTA-0123456789ABCDEF0123", new BigDecimal("100.00"), Instant.now());
        when(cuentaRepository.findByNumeroCuentaForUpdate(cuenta.getNumeroCuenta())).thenReturn(cuenta);
        var response = cuentaService.desactivar(" cta-0123456789abcdef0123 ");
        assertEquals(false, response.activa());
        assertEquals(new BigDecimal("100.00"), response.saldo());
        verify(cuentaRepository).saveAndFlush(cuenta);
        verifyNoInteractions(cliente);
    }

    @Test
    void desactivarOtraVezNoModificaLaFechaNiReescribe() {
        CuentaEntity cuenta = new CuentaEntity(UUID.randomUUID(), cliente,
                "CTA-0123456789ABCDEF0123", BigDecimal.ZERO, Instant.now());
        Instant baja = Instant.now();
        cuenta.desactivar(baja);
        when(cuentaRepository.findByNumeroCuentaForUpdate(cuenta.getNumeroCuenta())).thenReturn(cuenta);
        assertEquals(false, cuentaService.desactivar(cuenta.getNumeroCuenta()).activa());
        assertEquals(baja, cuenta.getFechaActualizacion());
        verify(cuentaRepository, never()).saveAndFlush(any());
    }

    @Test
    void desactivarCuentaInexistenteNoGuarda() {
        assertThrows(CuentaNoEncontradaException.class, () -> cuentaService.desactivar("CTA-FFFFFFFFFFFFFFFFFFFF"));
        verify(cuentaRepository, never()).saveAndFlush(any());
    }

    @Test
    void traduceFalloAlDesactivarCuenta() {
        when(cuentaRepository.findByNumeroCuentaForUpdate("CTA-FFFFFFFFFFFFFFFFFFFF"))
                .thenThrow(new DataAccessResourceFailureException("fallo"));
        assertThrows(CuentaPersistenceException.class, () -> cuentaService.desactivar("CTA-FFFFFFFFFFFFFFFFFFFF"));
    }

    @Test
    void consultaCuentaNormalizandoElNumero() {
        CuentaEntity cuenta = new CuentaEntity(UUID.randomUUID(), cliente,
                "CTA-0123456789ABCDEF0123", new BigDecimal("100.00"), Instant.now());
        when(cuentaRepository.findByNumeroCuenta(cuenta.getNumeroCuenta())).thenReturn(cuenta);
        var response = cuentaService.consultarPorNumeroCuenta(" cta-0123456789abcdef0123 ");
        assertEquals(cuenta.getNumeroCuenta(), response.numeroCuenta());
        assertEquals(new BigDecimal("100.00"), response.saldo());
    }

    @Test
    void cuentaInexistenteDevuelveExcepcionEspecifica() {
        assertThrows(CuentaNoEncontradaException.class,
                () -> cuentaService.consultarPorNumeroCuenta("CTA-FFFFFFFFFFFFFFFFFFFF"));
    }

    @Test
    void traduceFalloAlConsultarCuenta() {
        when(cuentaRepository.findByNumeroCuenta("CTA-FFFFFFFFFFFFFFFFFFFF"))
                .thenThrow(new DataAccessResourceFailureException("fallo"));
        assertThrows(CuentaPersistenceException.class,
                () -> cuentaService.consultarPorNumeroCuenta("CTA-FFFFFFFFFFFFFFFFFFFF"));
    }

    @Test
    void paginaCuentasActivas() {
        CuentaEntity cuenta = new CuentaEntity(UUID.randomUUID(), cliente,
                "CTA-0123456789ABCDEF0123", BigDecimal.ZERO, Instant.now());
        when(cuentaRepository.findAllByActivaTrue(any(Pageable.class)))
                .thenReturn(new PageImpl<>(List.of(cuenta)));
        assertEquals(1L, cuentaService.consultarActivas(0, 20).totalElementos());
    }

    @Test
    void rechazaPaginaMayorAlLimite() {
        assertThrows(ClienteValidationException.class, () -> cuentaService.consultarActivas(0, 101));
        verifyNoInteractions(cuentaRepository);
    }

    @Test
    void traduceFalloAlConsultarCuentasActivas() {
        when(cuentaRepository.findAllByActivaTrue(any(Pageable.class)))
                .thenThrow(new DataAccessResourceFailureException("fallo"));
        assertThrows(CuentaPersistenceException.class, () -> cuentaService.consultarActivas(0, 20));
    }

    @Test
    void formatoInvalidoNoEjecutaNingunaConsulta() {
        for (String numero : java.util.Arrays.asList(null, "", " ", "CTA-123", "CTA-0123456789ABCDEG0123")) {
            assertThrows(ClienteValidationException.class, () -> cuentaService.consultarPorNumeroCuenta(numero));
            assertThrows(ClienteValidationException.class, () -> cuentaService.consultarSaldo(numero));
            assertThrows(ClienteValidationException.class, () -> cuentaService.desactivar(numero));
        }
        verifyNoInteractions(cuentaRepository);
    }

    @Test
    void patchDeBajaEsIdempotenteYNoCambiaDatosBancarios() {
        var cuenta = new CuentaEntity(UUID.randomUUID(), cliente, "CTA-0123456789ABCDEF0123",
                new BigDecimal("100.00"), Instant.now());
        when(cuentaRepository.findByNumeroCuentaForUpdate(cuenta.getNumeroCuenta())).thenReturn(cuenta);
        var payload = new com.proyecto.servicios.model.cliente.ActualizarEstadoCuentaRequest(false);
        assertEquals(false, cuentaService.actualizarEstado(cuenta.getNumeroCuenta(), payload).activa());
        Instant fechaBaja = cuenta.getFechaActualizacion();
        assertEquals(new BigDecimal("100.00"), cuentaService.actualizarEstado(cuenta.getNumeroCuenta(), payload).saldo());
        assertEquals(fechaBaja, cuenta.getFechaActualizacion());
        verify(cuentaRepository).saveAndFlush(cuenta);
        verifyNoInteractions(cliente);
    }

    @Test
    void reactivarConservaSaldoYRepetirloNoReescribe() {
        when(cliente.isActivo()).thenReturn(true);
        CuentaEntity cuenta = cuentaInactiva();
        var activar = new com.proyecto.servicios.model.cliente.ActualizarEstadoCuentaRequest(true);
        var response = cuentaService.actualizarEstado(cuenta.getNumeroCuenta(), activar);
        assertTrue(response.activa());
        assertEquals(new BigDecimal("100.00"), response.saldo());
        cuentaService.actualizarEstado(cuenta.getNumeroCuenta(), activar);
        verify(cuentaRepository).saveAndFlush(cuenta);
    }

    @Test
    void noReactivaLaCuentaDeUnClienteInactivo() {
        CuentaEntity cuenta = cuentaInactiva();
        String numero = cuenta.getNumeroCuenta();
        var activar = new com.proyecto.servicios.model.cliente.ActualizarEstadoCuentaRequest(true);
        assertThrows(com.proyecto.servicios.exception.cliente.CuentaConflictException.class,
                () -> cuentaService.actualizarEstado(numero, activar));
        assertEquals(false, cuenta.isActiva());
        verify(cuentaRepository, never()).saveAndFlush(any());
    }

    @Test
    void bajaSimultaneaDelClienteDevuelveConflicto() {
        when(cliente.isActivo()).thenReturn(true);
        CuentaEntity cuenta = cuentaInactiva();
        when(cuentaRepository.saveAndFlush(cuenta))
                .thenThrow(new org.springframework.dao.DataIntegrityViolationException("trigger"));
        String numero = cuenta.getNumeroCuenta();
        var activar = new com.proyecto.servicios.model.cliente.ActualizarEstadoCuentaRequest(true);
        assertThrows(com.proyecto.servicios.exception.cliente.CuentaConflictException.class,
                () -> cuentaService.actualizarEstado(numero, activar));
    }

    @Test
    void noAsignaSaldoACuentaInactivaNiInexistente() {
        autenticarEjecutivo(UUID.randomUUID());
        var inactiva = asignacion(UUID.randomUUID(), cuentaInactiva().getNumeroCuenta(), "10.00");
        assertThrows(com.proyecto.servicios.exception.cliente.CuentaConflictException.class,
                () -> cuentaService.asignarSaldo(inactiva));
        var inexistente = asignacion(UUID.randomUUID(), "CTA-FFFFFFFFFFFFFFFFFFFF", "10.00");
        assertThrows(CuentaNoEncontradaException.class, () -> cuentaService.asignarSaldo(inexistente));
        verify(cuentaRepository, never()).saveAndFlush(any());
        verify(asignacionRepository, never()).saveAndFlush(any());
    }

    @Test
    void reutilizarLaSolicitudConOtroMontoDevuelveConflicto() {
        UUID ejecutivo = UUID.randomUUID();
        autenticarEjecutivo(ejecutivo);
        CuentaEntity cuenta = new CuentaEntity(UUID.randomUUID(), cliente,
                "CTA-0123456789ABCDEF0123", BigDecimal.ZERO, Instant.now());
        when(cuentaRepository.findByNumeroCuentaForUpdate(cuenta.getNumeroCuenta())).thenReturn(cuenta);
        UUID solicitud = UUID.randomUUID();
        when(asignacionRepository.findById(solicitud)).thenReturn(java.util.Optional.of(
                new com.proyecto.servicios.entity.sf.AsignacionSaldoEntity(solicitud, cuenta.getId(), ejecutivo,
                        new BigDecimal("10.00"), Instant.now())));
        var otroMonto = asignacion(solicitud, cuenta.getNumeroCuenta(), "20.00");
        assertThrows(com.proyecto.servicios.exception.cliente.CuentaConflictException.class,
                () -> cuentaService.asignarSaldo(otroMonto));
        cuentaService.asignarSaldo(asignacion(solicitud, cuenta.getNumeroCuenta(), "10"));
        assertEquals(BigDecimal.ZERO, cuenta.getSaldo());
        verify(cuentaRepository, never()).saveAndFlush(any());
    }

    private com.proyecto.servicios.model.cliente.AsignarSaldoRequest asignacion(UUID id, String numero, String monto) {
        return new com.proyecto.servicios.model.cliente.AsignarSaldoRequest(id, numero, new BigDecimal(monto));
    }

    private void autenticarEjecutivo(UUID id) {
        org.springframework.security.core.context.SecurityContextHolder.getContext().setAuthentication(
                org.springframework.security.authentication.UsernamePasswordAuthenticationToken.authenticated(
                        new com.proyecto.servicios.model.auth.AuthenticatedUser(id, UUID.randomUUID(), "e@example.com", "e"),
                        null, List.of(new org.springframework.security.core.authority.SimpleGrantedAuthority("ROLE_EJECUTIVO"))));
    }

    private CuentaEntity cuentaInactiva() {
        CuentaEntity cuenta = new CuentaEntity(UUID.randomUUID(), cliente,
                "CTA-0123456789ABCDEF0123", new BigDecimal("100.00"), Instant.now());
        cuenta.desactivar(Instant.now());
        when(cuentaRepository.findByNumeroCuentaForUpdate(cuenta.getNumeroCuenta())).thenReturn(cuenta);
        return cuenta;
    }

    @Test
    void noSePermiteOmitirElEstado() {
        String numero = "CTA-0123456789ABCDEF0123";
        var estadoAusente = new com.proyecto.servicios.model.cliente.ActualizarEstadoCuentaRequest(null);
        assertThrows(ClienteValidationException.class, () -> cuentaService.actualizarEstado(numero, null));
        assertThrows(ClienteValidationException.class, () -> cuentaService.actualizarEstado(numero, estadoAusente));
        verifyNoInteractions(cuentaRepository);
    }

    @Test
    void consultarSaldoHaceUnaSolaConsultaSinCargarCuentaNiCliente() {
        String numero = "CTA-0123456789ABCDEF0123";
        var saldo = new com.proyecto.servicios.model.cliente.SaldoCuentaResponse(numero, new BigDecimal("100.00"));
        when(cuentaRepository.consultarSaldo(numero)).thenReturn(saldo);
        assertSame(saldo, cuentaService.consultarSaldo(" cta-0123456789abcdef0123 "));
        verify(cuentaRepository).consultarSaldo(numero);
        org.mockito.Mockito.verifyNoMoreInteractions(cuentaRepository);
        verifyNoInteractions(cliente);
    }

    @Test
    void saldoInexistenteOFalloDeBaseTienenErroresControlados() {
        String numero = "CTA-FFFFFFFFFFFFFFFFFFFF";
        assertThrows(CuentaNoEncontradaException.class, () -> cuentaService.consultarSaldo(numero));
        when(cuentaRepository.consultarSaldo(numero)).thenThrow(new DataAccessResourceFailureException("sql privado"));
        assertThrows(CuentaPersistenceException.class, () -> cuentaService.consultarSaldo(numero));
    }
}
