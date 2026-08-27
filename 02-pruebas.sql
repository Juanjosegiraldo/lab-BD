-- ============================================================================
--  Manual tests - one block per requirement of the lab
-- ============================================================================
--
--  Replace `lab_juanjose` with your own schema and run the file after
--  `01-solucion.sql`. Blocks marked as "must fail" are supposed to raise an
--  error: that is the expected result, not a bug.
-- ============================================================================

SET search_path TO lab_juanjose;


-- ----------------------------------------------------------------------------
--  A1 - ajustar_precios_categoria
-- ----------------------------------------------------------------------------
SELECT id, nombre, precio FROM productos WHERE categoria_id = 1 ORDER BY id LIMIT 3;

CALL ajustar_precios_categoria(1, 10);   -- +10%

SELECT id, nombre, precio FROM productos WHERE categoria_id = 1 ORDER BY id LIMIT 3;


-- ----------------------------------------------------------------------------
--  A2 - registrar_cliente (returns the new id through the INOUT parameter)
-- ----------------------------------------------------------------------------
CALL registrar_cliente('Laura Gomez', 'laura.gomez@correo.com', '3101234567', NULL);

SELECT id, nombre, email FROM clientes WHERE email = 'laura.gomez@correo.com';


-- ----------------------------------------------------------------------------
--  B1 - procesar_venta
-- ----------------------------------------------------------------------------
CALL procesar_venta(1, ARRAY[3, 5], ARRAY[2, 1]);     -- valid sale

CALL procesar_venta(1, ARRAY[3], ARRAY[999999]);      -- must fail: not enough stock
CALL procesar_venta(99999, ARRAY[3], ARRAY[1]);       -- must fail: unknown customer
CALL procesar_venta(1, ARRAY[3, 5], ARRAY[1]);        -- must fail: array lengths differ

-- Only the valid sale should be here, with a total matching its lines.
SELECT v.id, v.cliente_id, v.total, v.estado
  FROM ventas v
 ORDER BY v.id DESC
 LIMIT 3;

SELECT d.venta_id, d.producto_id, d.cantidad, d.precio_unitario, d.subtotal
  FROM detalle_ventas d
 WHERE d.venta_id = (SELECT MAX(id) FROM ventas)
 ORDER BY d.id;


-- ----------------------------------------------------------------------------
--  B2 - reabastecer_bajo_stock
-- ----------------------------------------------------------------------------
UPDATE productos SET stock = 2 WHERE id IN (1, 2, 3);

CALL reabastecer_bajo_stock(50);

SELECT id, nombre, stock, stock_minimo FROM productos WHERE id IN (1, 2, 3) ORDER BY id;

-- Target level below the minimum: the product is skipped and a NOTICE explains why.
UPDATE productos SET stock = 1 WHERE id = 1;
CALL reabastecer_bajo_stock(2);


-- ----------------------------------------------------------------------------
--  C1 - calcular_margen / valor_inventario_producto
-- ----------------------------------------------------------------------------
SELECT calcular_margen(100000, 60000) AS margen_esperado_40;
SELECT calcular_margen(0, 0)          AS division_por_cero_devuelve_0;
SELECT valor_inventario_producto(1)   AS valor_producto_1;
SELECT valor_inventario_producto(99999) AS producto_inexistente_devuelve_0;


-- ----------------------------------------------------------------------------
--  C2 - reporte_inventario
-- ----------------------------------------------------------------------------
SELECT * FROM reporte_inventario() LIMIT 5;
SELECT * FROM reporte_inventario(2) LIMIT 5;
SELECT * FROM reporte_inventario() WHERE estado_stock <> 'OK' LIMIT 5;


-- ----------------------------------------------------------------------------
--  C3 - top_clientes
-- ----------------------------------------------------------------------------
SELECT * FROM top_clientes();     -- top 5 by default
SELECT * FROM top_clientes(10);   -- top 10


-- ----------------------------------------------------------------------------
--  D1 - trg_validar_producto
-- ----------------------------------------------------------------------------
-- must fail: negative price
INSERT INTO productos (nombre, precio, costo, stock, categoria_id)
VALUES ('Producto Test', -100, 50, 10, 1);

-- must fail: name shorter than 3 characters
INSERT INTO productos (nombre, precio, costo, stock, categoria_id)
VALUES ('ab', 100000, 60000, 10, 1);

-- valid: the name is trimmed and capitalised to "Mouse Gamer Test"
INSERT INTO productos (nombre, precio, costo, stock, categoria_id)
VALUES ('   mouse gamer test   ', 100000, 60000, 10, 1);

SELECT id, nombre, updated_at FROM productos WHERE nombre ILIKE '%gamer test%';


-- ----------------------------------------------------------------------------
--  D2 - trg_auditar_producto
-- ----------------------------------------------------------------------------
UPDATE productos SET precio = precio + 1000 WHERE id = 5;

DELETE FROM productos WHERE nombre = 'Mouse Gamer Test';   -- test row, has no sales

SELECT operacion, datos_anteriores -> 'precio' AS precio_anterior,
                  datos_nuevos     -> 'precio' AS precio_nuevo
  FROM auditoria
 WHERE tabla = 'productos'
 ORDER BY id DESC
 LIMIT 3;


-- ----------------------------------------------------------------------------
--  D3 - trg_alerta_stock
-- ----------------------------------------------------------------------------
UPDATE productos SET stock = 3 WHERE id = 9;   -- STOCK_BAJO
UPDATE productos SET stock = 0 WHERE id = 9;   -- SIN_STOCK

SELECT producto_id, tipo, mensaje FROM alertas WHERE producto_id = 9 ORDER BY id DESC LIMIT 2;

-- Integration: the sale discounts stock and the trigger raises the alert alone.
UPDATE productos SET stock = 8, stock_minimo = 5 WHERE id = 9;
CALL procesar_venta(1, ARRAY[9], ARRAY[5]);

SELECT producto_id, tipo, mensaje FROM alertas ORDER BY id DESC LIMIT 3;


-- ----------------------------------------------------------------------------
--  E - resumen_ventas_dia / cerrar_dia_ventas
-- ----------------------------------------------------------------------------
SELECT * FROM resumen_ventas_dia(CURRENT_DATE);

CALL cerrar_dia_ventas();

SELECT operacion, datos_nuevos
  FROM auditoria
 WHERE operacion = 'CIERRE_DIA'
 ORDER BY id DESC
 LIMIT 1;
