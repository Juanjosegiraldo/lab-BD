-- ============================================================================
--  TechStore - Stored procedures, functions and triggers
--  PostgreSQL / PL/pgSQL
-- ============================================================================
--
--  Before running: replace `lab_juanjose` with your own schema name.
--  Run `00-setup-mi-esquema.sql` first, then this file, then `02-pruebas.sql`.
--
--  Objects created here:
--    Procedures : ajustar_precios_categoria, registrar_cliente, procesar_venta,
--                 reabastecer_bajo_stock, cerrar_dia_ventas
--    Functions  : calcular_margen, valor_inventario_producto,
--                 reporte_inventario, top_clientes, resumen_ventas_dia
--    Triggers   : trg_validar_producto, trg_auditar_producto, trg_alerta_stock
-- ============================================================================

SET search_path TO lab_juanjose;


-- ============================================================================
--  PART A - Basic stored procedures
-- ============================================================================

-- A1. Raise the price of every product in a category by a percentage.
--     GET DIAGNOSTICS reads how many rows the previous UPDATE touched.
CREATE OR REPLACE PROCEDURE ajustar_precios_categoria(
    p_categoria_id INT,
    p_porcentaje   DECIMAL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_afectados INT;
BEGIN
    UPDATE productos
       SET precio     = ROUND(precio * (1 + p_porcentaje / 100), 2),
           updated_at = CURRENT_TIMESTAMP
     WHERE categoria_id = p_categoria_id;

    GET DIAGNOSTICS v_afectados = ROW_COUNT;

    RAISE NOTICE 'Productos actualizados en la categoria %: %', p_categoria_id, v_afectados;
END;
$$;


-- A2. Insert a customer and return the generated id through an INOUT parameter.
--     Procedures have no RETURNS, so INOUT is how a value gets back to the caller.
CREATE OR REPLACE PROCEDURE registrar_cliente(
    p_nombre        VARCHAR,
    p_email         VARCHAR,
    p_telefono      VARCHAR,
    INOUT p_nuevo_id INT
)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO clientes (nombre, email, telefono)
    VALUES (p_nombre, p_email, p_telefono)
    RETURNING id INTO p_nuevo_id;

    RAISE NOTICE 'Cliente registrado con id %', p_nuevo_id;
END;
$$;


-- ============================================================================
--  PART B - Advanced procedures (validation, loops, transactions)
-- ============================================================================

-- B1. Register a full sale from two parallel arrays: product i is sold in
--     quantity i.
--
--     The procedure validates EVERYTHING first and only then writes. Any
--     RAISE EXCEPTION aborts the transaction, so a failed call leaves no
--     header, no lines and no stock movement behind. COMMIT at the end makes
--     the successful case permanent.
CREATE OR REPLACE PROCEDURE procesar_venta(
    p_cliente_id   INT,
    p_producto_ids INT[],
    p_cantidades   INT[]
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_venta_id  INT;
    v_total     DECIMAL(12,2) := 0;
    v_precio    DECIMAL(12,2);
    v_subtotal  DECIMAL(12,2);
    v_stock     INT;
    v_nombre    VARCHAR;
    v_activo    BOOLEAN;
    v_items     INT;
    i           INT;
BEGIN
    -- 1. The customer must exist.
    IF NOT EXISTS (SELECT 1 FROM clientes WHERE id = p_cliente_id) THEN
        RAISE EXCEPTION 'El cliente % no existe', p_cliente_id;
    END IF;

    -- 2. Both arrays must have the same length and at least one item.
    v_items := COALESCE(array_length(p_producto_ids, 1), 0);

    IF v_items = 0 THEN
        RAISE EXCEPTION 'Debe enviar al menos un producto';
    END IF;

    IF v_items <> COALESCE(array_length(p_cantidades, 1), 0) THEN
        RAISE EXCEPTION 'Los arrays de productos y cantidades deben tener la misma longitud';
    END IF;

    -- 3 y 4. Check every product and its stock BEFORE writing anything.
    FOR i IN 1..v_items LOOP
        SELECT nombre, stock, activo
          INTO v_nombre, v_stock, v_activo
          FROM productos
         WHERE id = p_producto_ids[i];

        IF NOT FOUND THEN
            RAISE EXCEPTION 'El producto % no existe', p_producto_ids[i];
        END IF;

        IF NOT v_activo THEN
            RAISE EXCEPTION 'El producto % (%) esta inactivo', p_producto_ids[i], v_nombre;
        END IF;

        IF p_cantidades[i] <= 0 THEN
            RAISE EXCEPTION 'La cantidad del producto % debe ser mayor a 0', p_producto_ids[i];
        END IF;

        IF v_stock < p_cantidades[i] THEN
            RAISE EXCEPTION 'Stock insuficiente de % (disponible %, solicitado %)',
                            v_nombre, v_stock, p_cantidades[i];
        END IF;
    END LOOP;

    -- Sale header. The real total is calculated below.
    INSERT INTO ventas (cliente_id, total, estado)
    VALUES (p_cliente_id, 0, 'COMPLETADA')
    RETURNING id INTO v_venta_id;

    -- One line per product + stock discount.
    FOR i IN 1..v_items LOOP
        SELECT precio INTO v_precio FROM productos WHERE id = p_producto_ids[i];

        v_subtotal := v_precio * p_cantidades[i];

        INSERT INTO detalle_ventas (venta_id, producto_id, cantidad, precio_unitario, subtotal)
        VALUES (v_venta_id, p_producto_ids[i], p_cantidades[i], v_precio, v_subtotal);

        UPDATE productos
           SET stock = stock - p_cantidades[i]
         WHERE id = p_producto_ids[i];

        v_total := v_total + v_subtotal;
    END LOOP;

    UPDATE ventas SET total = v_total WHERE id = v_venta_id;

    COMMIT;

    RAISE NOTICE 'Venta % registrada. Total: %', v_venta_id, v_total;
END;
$$;


-- B2. Refill every active product that is at or below its minimum stock.
--     A product is skipped when the target level would still leave it below
--     its own minimum.
CREATE OR REPLACE PROCEDURE reabastecer_bajo_stock(p_nivel_objetivo INT)
LANGUAGE plpgsql
AS $$
DECLARE
    v_producto     RECORD;
    v_reabastecidos INT := 0;
BEGIN
    FOR v_producto IN
        SELECT id, nombre, stock, stock_minimo
          FROM productos
         WHERE activo = TRUE
           AND stock <= stock_minimo
         ORDER BY id
    LOOP
        IF p_nivel_objetivo < v_producto.stock_minimo THEN
            RAISE NOTICE 'Producto % (%) omitido: el nivel objetivo % es menor que su stock minimo %',
                         v_producto.id, v_producto.nombre, p_nivel_objetivo, v_producto.stock_minimo;
            CONTINUE;
        END IF;

        UPDATE productos
           SET stock = p_nivel_objetivo
         WHERE id = v_producto.id;

        v_reabastecidos := v_reabastecidos + 1;
    END LOOP;

    RAISE NOTICE 'Productos reabastecidos: %', v_reabastecidos;
END;
$$;


-- ============================================================================
--  PART C - Functions
-- ============================================================================

-- C1a. Profit margin as a percentage. It only works with its arguments and
--      never reads a table, so it is IMMUTABLE. Price 0 returns 0 instead of
--      failing with a division by zero.
CREATE OR REPLACE FUNCTION calcular_margen(
    p_precio DECIMAL,
    p_costo  DECIMAL
)
RETURNS DECIMAL
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_precio IS NULL OR p_costo IS NULL OR p_precio = 0 THEN
        RETURN 0;
    END IF;

    RETURN ROUND(((p_precio - p_costo) / p_precio) * 100, 2);
END;
$$;


-- C1b. Stock value of one product (price * stock). It reads a table, so it is
--      STABLE. An unknown id returns 0.
CREATE OR REPLACE FUNCTION valor_inventario_producto(p_producto_id INT)
RETURNS DECIMAL
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_valor DECIMAL(12,2);
BEGIN
    SELECT precio * stock
      INTO v_valor
      FROM productos
     WHERE id = p_producto_id;

    RETURN COALESCE(v_valor, 0);
END;
$$;


-- C2. Inventory report. Passing NULL returns every product; passing a category
--     id filters by it. Reuses both functions from C1.
CREATE OR REPLACE FUNCTION reporte_inventario(p_categoria_id INT DEFAULT NULL)
RETURNS TABLE (
    producto     VARCHAR,
    categoria    VARCHAR,
    stock        INT,
    estado_stock TEXT,
    margen       DECIMAL,
    valor_bodega DECIMAL
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN QUERY
    SELECT p.nombre,
           c.nombre,
           p.stock,
           CASE
               WHEN p.stock = 0                 THEN 'SIN STOCK'
               WHEN p.stock <= p.stock_minimo   THEN 'BAJO'
               ELSE 'OK'
           END::TEXT,
           calcular_margen(p.precio, p.costo),
           valor_inventario_producto(p.id)
      FROM productos p
      LEFT JOIN categorias c ON c.id = p.categoria_id
     WHERE p_categoria_id IS NULL
        OR p.categoria_id = p_categoria_id
     ORDER BY 6 DESC;   -- column 6 = valor_bodega
END;
$$;


-- C3. Customers who spent the most, counting only completed sales.
CREATE OR REPLACE FUNCTION top_clientes(p_limite INT DEFAULT 5)
RETURNS TABLE (
    cliente       VARCHAR,
    num_compras   BIGINT,
    total_gastado DECIMAL
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN QUERY
    SELECT c.nombre,
           COUNT(v.id),
           COALESCE(SUM(v.total), 0)
      FROM clientes c
      JOIN ventas v ON v.cliente_id = c.id
     WHERE v.estado = 'COMPLETADA'
     GROUP BY c.id, c.nombre
     ORDER BY 3 DESC
     LIMIT p_limite;
END;
$$;


-- ============================================================================
--  PART D - Triggers
--  Each trigger needs two objects: the trigger function and the trigger that
--  attaches it to the table.
-- ============================================================================

-- D1. BEFORE INSERT OR UPDATE: reject invalid rows and normalise the name.
--     In a BEFORE trigger, changing NEW.column changes what actually gets
--     stored, and returning NEW allows the operation to continue.
CREATE OR REPLACE FUNCTION fn_validar_producto()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.precio IS NULL OR NEW.precio <= 0 THEN
        RAISE EXCEPTION 'El precio debe ser mayor a 0 (recibido: %)', NEW.precio;
    END IF;

    IF NEW.costo IS NULL OR NEW.costo <= 0 THEN
        RAISE EXCEPTION 'El costo debe ser mayor a 0 (recibido: %)', NEW.costo;
    END IF;

    IF NEW.stock < 0 THEN
        RAISE EXCEPTION 'El stock no puede ser negativo (recibido: %)', NEW.stock;
    END IF;

    IF LENGTH(TRIM(COALESCE(NEW.nombre, ''))) < 3 THEN
        RAISE EXCEPTION 'El nombre debe tener al menos 3 caracteres';
    END IF;

    NEW.nombre     := INITCAP(TRIM(NEW.nombre));
    NEW.updated_at := CURRENT_TIMESTAMP;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validar_producto ON productos;

CREATE TRIGGER trg_validar_producto
BEFORE INSERT OR UPDATE ON productos
FOR EACH ROW
EXECUTE FUNCTION fn_validar_producto();


-- D2. AFTER INSERT/UPDATE/DELETE: keep a copy of the old and new row in
--     `auditoria`. TG_OP tells which operation fired the trigger and
--     to_jsonb() converts the whole row in one step.
CREATE OR REPLACE FUNCTION fn_auditar_producto()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO auditoria (tabla, operacion, datos_anteriores, datos_nuevos)
        VALUES ('productos', TG_OP, NULL, to_jsonb(NEW));
        RETURN NEW;

    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO auditoria (tabla, operacion, datos_anteriores, datos_nuevos)
        VALUES ('productos', TG_OP, to_jsonb(OLD), to_jsonb(NEW));
        RETURN NEW;

    ELSE  -- DELETE
        INSERT INTO auditoria (tabla, operacion, datos_anteriores, datos_nuevos)
        VALUES ('productos', TG_OP, to_jsonb(OLD), NULL);
        RETURN OLD;
    END IF;
END;
$$;

DROP TRIGGER IF EXISTS trg_auditar_producto ON productos;

CREATE TRIGGER trg_auditar_producto
AFTER INSERT OR UPDATE OR DELETE ON productos
FOR EACH ROW
EXECUTE FUNCTION fn_auditar_producto();


-- D3. AFTER UPDATE: create an inventory alert when stock becomes critical.
--     The WHEN clause on the trigger skips updates that did not touch stock,
--     so the function only runs when it is actually needed.
CREATE OR REPLACE FUNCTION fn_alerta_stock()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.stock = 0 THEN
        INSERT INTO alertas (producto_id, tipo, mensaje)
        VALUES (NEW.id, 'SIN_STOCK',
                FORMAT('El producto "%s" se quedo sin stock (stock actual: %s)',
                       NEW.nombre, NEW.stock));

    ELSIF NEW.stock <= NEW.stock_minimo THEN
        INSERT INTO alertas (producto_id, tipo, mensaje)
        VALUES (NEW.id, 'STOCK_BAJO',
                FORMAT('El producto "%s" esta bajo el minimo (stock actual: %s, minimo: %s)',
                       NEW.nombre, NEW.stock, NEW.stock_minimo));
    END IF;

    RETURN NULL;  -- the return value of an AFTER trigger is ignored
END;
$$;

DROP TRIGGER IF EXISTS trg_alerta_stock ON productos;

CREATE TRIGGER trg_alerta_stock
AFTER UPDATE ON productos
FOR EACH ROW
WHEN (OLD.stock IS DISTINCT FROM NEW.stock)
EXECUTE FUNCTION fn_alerta_stock();


-- ============================================================================
--  PART E - Daily closing (a procedure consuming a table function)
-- ============================================================================

-- E1. One-row summary of the completed sales of a given day.
--     Aggregates always return a row, so num_ventas is 0 when there are none.
CREATE OR REPLACE FUNCTION resumen_ventas_dia(p_fecha DATE)
RETURNS TABLE (
    total_dia       DECIMAL,
    num_ventas      BIGINT,
    ticket_promedio DECIMAL
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    RETURN QUERY
    SELECT COALESCE(SUM(v.total), 0),
           COUNT(*),
           COALESCE(ROUND(AVG(v.total), 2), 0)
      FROM ventas v
     WHERE v.estado = 'COMPLETADA'
       AND v.fecha::DATE = p_fecha;
END;
$$;


-- E2. Store today's summary in `auditoria`. A day without sales is not an
--     error, it just does not produce a record.
CREATE OR REPLACE PROCEDURE cerrar_dia_ventas()
LANGUAGE plpgsql
AS $$
DECLARE
    v_resumen RECORD;
BEGIN
    SELECT * INTO v_resumen FROM resumen_ventas_dia(CURRENT_DATE);

    IF v_resumen.num_ventas = 0 THEN
        RAISE NOTICE 'No hubo ventas completadas el % . No se registra cierre.', CURRENT_DATE;
        RETURN;
    END IF;

    INSERT INTO auditoria (tabla, operacion, datos_anteriores, datos_nuevos)
    VALUES ('ventas', 'CIERRE_DIA', NULL,
            jsonb_build_object(
                'fecha',           CURRENT_DATE,
                'total_dia',       v_resumen.total_dia,
                'num_ventas',      v_resumen.num_ventas,
                'ticket_promedio', v_resumen.ticket_promedio
            ));

    RAISE NOTICE 'Cierre del dia % registrado. Ventas: %, Total: %',
                 CURRENT_DATE, v_resumen.num_ventas, v_resumen.total_dia;
END;
$$;
