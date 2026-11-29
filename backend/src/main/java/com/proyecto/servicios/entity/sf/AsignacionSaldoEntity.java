package com.proyecto.servicios.entity.sf;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import lombok.Getter;
import lombok.NoArgsConstructor;
import org.springframework.data.domain.Persistable;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/** Registro inmutable de quien agrego saldo a una cuenta, cuanto y cuando. */
@Entity
@Table(name = "asignaciones_saldo")
@Getter
@NoArgsConstructor(access = lombok.AccessLevel.PROTECTED)
public class AsignacionSaldoEntity implements Persistable<UUID> {
    @Id
    private UUID id;

    @Column(name = "cuenta_id", nullable = false, updatable = false)
    private UUID cuentaId;

    @Column(name = "ejecutivo_id", nullable = false, updatable = false)
    private UUID ejecutivoId;

    @Column(nullable = false, updatable = false, precision = 19, scale = 2)
    private BigDecimal monto;

    @Column(nullable = false, updatable = false)
    private Instant fecha;

    public AsignacionSaldoEntity(UUID id, UUID cuentaId, UUID ejecutivoId, BigDecimal monto, Instant fecha) {
        this.id = id;
        this.cuentaId = cuentaId;
        this.ejecutivoId = ejecutivoId;
        this.monto = monto;
        this.fecha = fecha;
    }

    // Siempre inserta: un id repetido falla por la llave primaria en vez de actualizar el registro.
    @Override
    public boolean isNew() { return true; }
}
