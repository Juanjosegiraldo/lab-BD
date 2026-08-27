-- ============================================================================
--  LABORATORIO AUTÓNOMO — SEMANA 1  |  SCRIPT DE PREPARACIÓN
--  TechStore · PostgreSQL · RIWI
-- ============================================================================
--
--  QUÉ HACE ESTE SCRIPT:
--    Crea TU espacio de trabajo personal (un esquema con tu nombre) y copia
--    dentro los datos de TechStore desde el esquema compartido `public`.
--    A partir de ahí trabajas SOLO en tu esquema, sin afectar a nadie.
--
--  CÓMO USARLO (una sola vez):
--    1. Reemplaza la palabra  tunombre  por tu nombre real en TODO el script.
--       Usa minúsculas, sin espacios, sin tildes, sin ñ.
--       Ejemplos válidos:  lab_ana   lab_juanp   lab_maria_g
--    2. Ejecuta el script completo.
--    3. Al final verás un resumen con los conteos de filas. Deben coincidir
--       con los del seed (categorias 10, productos 80, clientes 100, etc.).
--
--  ⚠️  REINICIAR DESDE CERO:
--    Este script BORRA y recrea tu esquema cada vez que lo corres. Si ya
--    avanzaste y NO quieres perder tu trabajo, NO lo vuelvas a ejecutar.
--    Si quieres empezar limpio, simplemente córrelo de nuevo.
--
--  🔑  IMPORTANTE — CADA VEZ QUE TE CONECTES:
--    El `search_path` solo dura mientras la sesión está abierta. Cada vez que
--    abras una conexión nueva, ejecuta primero esta línea (con tu nombre):
--        SET search_path TO lab_juanjose;
--    Así, cuando escribas `SELECT * FROM productos` trabajarás sobre TU copia.
-- ============================================================================


-- ----------------------------------------------------------------------------
--  PASO 1 — Crear tu esquema limpio y posicionarte en él
-- ----------------------------------------------------------------------------
DROP SCHEMA IF EXISTS lab_juanjose CASCADE;
CREATE SCHEMA lab_juanjose;
SET search_path TO lab_juanjose;


-- ----------------------------------------------------------------------------
--  PASO 2 — Crear la estructura de tablas dentro de tu esquema
--           (las llaves foráneas se resuelven dentro de tu propio esquema
--            gracias al search_path)
-- ----------------------------------------------------------------------------
CREATE TABLE categorias (
    id          SERIAL PRIMARY KEY,
    nombre      VARCHAR(50) UNIQUE NOT NULL,
    descripcion TEXT,
    activa      BOOLEAN DEFAULT TRUE
);

CREATE TABLE productos (
    id           SERIAL PRIMARY KEY,
    nombre       VARCHAR(100) NOT NULL,
    descripcion  TEXT,
    precio       DECIMAL(12,2) NOT NULL,
    costo        DECIMAL(12,2) NOT NULL,
    stock        INT NOT NULL DEFAULT 0,
    stock_minimo INT NOT NULL DEFAULT 5,
    categoria_id INT REFERENCES categorias(id),
    activo       BOOLEAN DEFAULT TRUE,
    created_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at   TIMESTAMP
);

CREATE TABLE clientes (
    id         SERIAL PRIMARY KEY,
    nombre     VARCHAR(100) NOT NULL,
    email      VARCHAR(100) UNIQUE,
    telefono   VARCHAR(20),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE ventas (
    id         SERIAL PRIMARY KEY,
    cliente_id INT REFERENCES clientes(id),
    fecha      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    total      DECIMAL(12,2) DEFAULT 0,
    estado     VARCHAR(20) DEFAULT 'COMPLETADA'
);

CREATE TABLE detalle_ventas (
    id              SERIAL PRIMARY KEY,
    venta_id        INT REFERENCES ventas(id),
    producto_id     INT REFERENCES productos(id),
    cantidad        INT NOT NULL,
    precio_unitario DECIMAL(12,2) NOT NULL,
    subtotal        DECIMAL(12,2) NOT NULL
);

CREATE TABLE historial_precios (
    id              SERIAL PRIMARY KEY,
    producto_id     INT REFERENCES productos(id),
    precio_anterior DECIMAL(12,2),
    precio_nuevo    DECIMAL(12,2),
    fecha           TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE alertas (
    id          SERIAL PRIMARY KEY,
    producto_id INT REFERENCES productos(id),
    tipo        VARCHAR(30) NOT NULL,
    mensaje     TEXT NOT NULL,
    resuelta    BOOLEAN DEFAULT FALSE,
    fecha       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE auditoria (
    id               SERIAL PRIMARY KEY,
    tabla            VARCHAR(50) NOT NULL,
    operacion        VARCHAR(10) NOT NULL,
    datos_anteriores JSONB,
    datos_nuevos     JSONB,
    usuario          VARCHAR(50) DEFAULT CURRENT_USER,
    fecha            TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);


-- ----------------------------------------------------------------------------
--  PASO 3 — Copiar los datos desde el seed compartido (public)
--           El orden respeta las dependencias de llaves foráneas.
-- ----------------------------------------------------------------------------
INSERT INTO categorias        SELECT * FROM public.categorias;
INSERT INTO clientes          SELECT * FROM public.clientes;
INSERT INTO productos         SELECT * FROM public.productos;
INSERT INTO ventas            SELECT * FROM public.ventas;
INSERT INTO detalle_ventas    SELECT * FROM public.detalle_ventas;
INSERT INTO historial_precios SELECT * FROM public.historial_precios;
INSERT INTO alertas           SELECT * FROM public.alertas;
INSERT INTO auditoria         SELECT * FROM public.auditoria;


-- ----------------------------------------------------------------------------
--  PASO 4 — Ajustar las secuencias (SERIAL) para que los próximos INSERT
--           no choquen con los IDs copiados.
-- ----------------------------------------------------------------------------
SELECT setval(pg_get_serial_sequence('categorias','id'),        COALESCE((SELECT MAX(id) FROM categorias),1));
SELECT setval(pg_get_serial_sequence('productos','id'),         COALESCE((SELECT MAX(id) FROM productos),1));
SELECT setval(pg_get_serial_sequence('clientes','id'),          COALESCE((SELECT MAX(id) FROM clientes),1));
SELECT setval(pg_get_serial_sequence('ventas','id'),            COALESCE((SELECT MAX(id) FROM ventas),1));
SELECT setval(pg_get_serial_sequence('detalle_ventas','id'),    COALESCE((SELECT MAX(id) FROM detalle_ventas),1));
SELECT setval(pg_get_serial_sequence('historial_precios','id'), COALESCE((SELECT MAX(id) FROM historial_precios),1));
SELECT setval(pg_get_serial_sequence('alertas','id'),           COALESCE((SELECT MAX(id) FROM alertas),1));
SELECT setval(pg_get_serial_sequence('auditoria','id'),         COALESCE((SELECT MAX(id) FROM auditoria),1));


-- ----------------------------------------------------------------------------
--  PASO 5 — Verificación
--           Si algún conteo es 0, el seed no está cargado en `public`.
--           Avisa a tu instructor en ese caso.
-- ----------------------------------------------------------------------------
SELECT 'categorias'        AS tabla, COUNT(*) AS filas FROM categorias
UNION ALL SELECT 'productos',        COUNT(*) FROM productos
UNION ALL SELECT 'clientes',         COUNT(*) FROM clientes
UNION ALL SELECT 'ventas',           COUNT(*) FROM ventas
UNION ALL SELECT 'detalle_ventas',   COUNT(*) FROM detalle_ventas
UNION ALL SELECT 'historial_precios',COUNT(*) FROM historial_precios
UNION ALL SELECT 'alertas',          COUNT(*) FROM alertas
UNION ALL SELECT 'auditoria',        COUNT(*) FROM auditoria
ORDER BY tabla;

-- ✅ Si ves los conteos, tu entorno está listo. ¡A trabajar en el laboratorio!
