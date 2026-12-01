-- Los clientes guardan el texto: quien ya las tenia las conserva hasta editar sus datos.
DELETE FROM cat_ocupaciones WHERE nombre IN ('Estudiante', 'Jubilado(a) o pensionado(a)');
