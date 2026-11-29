-- Quien agrego saldo, cuanto y cuando. El id lo genera la app: repetir la solicitud no suma dos veces.
CREATE TABLE asignaciones_saldo (
    id uuid PRIMARY KEY,
    cuenta_id uuid NOT NULL REFERENCES cuentas(id),
    ejecutivo_id uuid NOT NULL REFERENCES app_users(id),
    monto numeric(19,2) NOT NULL CONSTRAINT ck_asignaciones_saldo_monto CHECK (
        monto > 0 AND monto NOT IN ('NaN'::numeric, 'Infinity'::numeric, '-Infinity'::numeric)
    ),
    fecha timestamp with time zone NOT NULL
);
