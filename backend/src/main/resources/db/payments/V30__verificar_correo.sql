-- Las cuentas que ya existen quedan como verificadas; las nuevas confirman su correo al entrar por primera vez.
ALTER TABLE app_users ADD COLUMN email_verified BOOLEAN NOT NULL DEFAULT TRUE;
