-- ============================================================================
--  AUTOEVALUACIÓN — Laboratorio Autónomo Semana 1
--  TechStore · PostgreSQL · RIWI
-- ============================================================================
--
--  CÓMO USARLO:
--    1. Reemplaza  lab_juanjose  por tu esquema en TODAS las líneas marcadas 👈
--    2. Ejecuta el script completo DESPUÉS de haber creado todos tus objetos.
--    3. Revisa la columna "resultado": debe decir OK en cada fila.
--
--  Verifica que existan los 13 objetos requeridos (procedimientos, funciones
--  y funciones trigger) MÁS los 3 triggers enganchados a la tabla productos.
--  La prueba funcional la haces tú con los criterios de aceptación del enunciado.
-- ============================================================================

SET search_path TO lab_juanjose;   -- 👈 CAMBIA esto por tu esquema


-- ----------------------------------------------------------------------------
--  1) Existencia de procedimientos, funciones y funciones trigger
-- ----------------------------------------------------------------------------
WITH requeridos(parte, objeto, tipo) AS (
    VALUES
        ('A1', 'ajustar_precios_categoria',  'procedure'),
        ('A2', 'registrar_cliente',          'procedure'),
        ('B1', 'procesar_venta',             'procedure'),
        ('B2', 'reabastecer_bajo_stock',     'procedure'),
        ('C1', 'calcular_margen',            'function'),
        ('C1', 'valor_inventario_producto',  'function'),
        ('C2', 'reporte_inventario',         'function'),
        ('C3', 'top_clientes',               'function'),
        ('D1', 'fn_validar_producto',        'trigger fn'),
        ('D2', 'fn_auditar_producto',        'trigger fn'),
        ('D3', 'fn_alerta_stock',            'trigger fn'),
        ('E',  'resumen_ventas_dia',         'function'),
        ('E',  'cerrar_dia_ventas',          'procedure')
)
SELECT
    r.parte,
    r.objeto,
    r.tipo,
    CASE WHEN p.proname IS NOT NULL THEN '✅ OK' ELSE '❌ FALTA' END AS resultado
FROM requeridos r
LEFT JOIN pg_proc p
    ON p.proname = r.objeto
   AND p.pronamespace = 'lab_juanjose'::regnamespace   -- 👈 CAMBIA esto
ORDER BY r.parte, r.objeto;


-- ----------------------------------------------------------------------------
--  2) Existencia de los TRIGGERS enganchados a la tabla productos
-- ----------------------------------------------------------------------------
WITH triggers_req(parte, trigger_name) AS (
    VALUES
        ('D1', 'trg_validar_producto'),
        ('D2', 'trg_auditar_producto'),
        ('D3', 'trg_alerta_stock')
)
SELECT
    tr.parte,
    tr.trigger_name,
    CASE WHEN t.tgname IS NOT NULL THEN '✅ OK' ELSE '❌ FALTA' END AS resultado
FROM triggers_req tr
LEFT JOIN pg_trigger t
    ON t.tgname = tr.trigger_name
   AND t.tgrelid = 'lab_juanjose.productos'::regclass   -- 👈 CAMBIA esto
   AND NOT t.tgisinternal
ORDER BY tr.parte;


-- ----------------------------------------------------------------------------
--  3) Resumen de avance
-- ----------------------------------------------------------------------------
SELECT
    (SELECT COUNT(*) FROM pg_proc
      WHERE pronamespace = 'lab_juanjose'::regnamespace   -- 👈 CAMBIA esto
        AND proname IN (
            'ajustar_precios_categoria','registrar_cliente','procesar_venta',
            'reabastecer_bajo_stock','calcular_margen','valor_inventario_producto',
            'reporte_inventario','top_clientes','fn_validar_producto',
            'fn_auditar_producto','fn_alerta_stock','resumen_ventas_dia','cerrar_dia_ventas'
        )) AS objetos_de_13,
    (SELECT COUNT(*) FROM pg_trigger
      WHERE tgrelid = 'lab_juanjose.productos'::regclass   -- 👈 CAMBIA esto
        AND NOT tgisinternal
        AND tgname IN ('trg_validar_producto','trg_auditar_producto','trg_alerta_stock')
    ) AS triggers_de_3;


-- ----------------------------------------------------------------------------
--  4) Listado de TODO lo que creaste en tu esquema
-- ----------------------------------------------------------------------------
SELECT p.proname AS objeto,
       CASE p.prokind WHEN 'p' THEN 'procedimiento' WHEN 'f' THEN 'función' END AS tipo
FROM pg_proc p
WHERE p.pronamespace = 'lab_juanjose'::regnamespace   -- 👈 CAMBIA esto
ORDER BY p.prokind, p.proname;

SELECT t.tgname AS trigger, c.relname AS tabla
FROM pg_trigger t
JOIN pg_class c ON c.oid = t.tgrelid
WHERE c.relnamespace = 'lab_juanjose'::regnamespace   -- 👈 CAMBIA esto
  AND NOT t.tgisinternal
ORDER BY t.tgname;
