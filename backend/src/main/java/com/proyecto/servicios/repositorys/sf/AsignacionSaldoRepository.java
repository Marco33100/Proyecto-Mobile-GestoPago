package com.proyecto.servicios.repositorys.sf;

import com.proyecto.servicios.entity.sf.AsignacionSaldoEntity;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.UUID;

public interface AsignacionSaldoRepository extends JpaRepository<AsignacionSaldoEntity, UUID> {
}
