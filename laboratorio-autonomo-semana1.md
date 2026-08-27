# 🧪 Laboratorio Autónomo — Semana 1
## Automatización dentro del motor: Procedimientos, Funciones y Triggers
### TechStore · PostgreSQL · RIWI

---

> **Modalidad:** Individual y autónomo. Lo resuelves por tu cuenta, a tu ritmo.
> **Temas:** Procedimientos almacenados, procedimientos avanzados, funciones y triggers (Días 1 a 4).
> **Entrega:** Un único archivo `.sql` con todo tu código + el resultado de la autoevaluación.
> **Puntaje:** 100 puntos. Mínimo aprobatorio: 70.

---

## 🎯 Contexto

Eres el **desarrollador de base de datos de TechStore**, una tienda de tecnología. El gerente quiere que las reglas del negocio (validaciones, cálculos, procesamiento de ventas, auditoría) vivan **dentro de la base de datos**, para que cualquier aplicación — web, móvil o de escritorio — obtenga siempre el mismo comportamiento sin duplicar lógica.

Tu misión es construir ese "motor de reglas" usando procedimientos almacenados, funciones y triggers. El laboratorio está dividido en 5 partes que suben de dificultad y una prueba integradora final.

---

## 🔌 Paso 1 — Conéctate a la base de datos

Usa cualquier cliente SQL (DBeaver, TablePlus, DataGrip o `psql`). Datos de conexión:

> 🔐 **Las credenciales reales no están en este repositorio.** Pídelas a tu
> instructor y guárdalas en un archivo `.env` local (ignorado por git).

| Parámetro | Valor |
|---|---|
| **Host** | `<HOST>` |
| **Puerto** | `5432` |
| **Base de datos** | `postgres` |
| **Usuario** | `<USUARIO>` |
| **Contraseña** | `<CONTRASEÑA>` |

> ⚠️ **Si usas DBeaver:** en la pestaña **SSL** de la conexión, activa **Use SSL** y en `SSL mode` selecciona **`require`**. Sin esto la conexión falla.
>
> **Cadena de conexión para `psql`:**
> ```
> psql "postgresql://<USUARIO>:<CONTRASEÑA>@<HOST>:5432/postgres?sslmode=require"
> ```

---

## 🏗️ Paso 2 — Prepara tu espacio de trabajo

Todos los coders comparten la misma base de datos, así que **cada uno trabaja en su propio esquema** para no pisar el trabajo de los demás.

1. Abre el archivo **`00-setup-mi-esquema.sql`**.
2. Reemplaza la palabra `tunombre` por tu nombre (minúsculas, sin espacios ni tildes). Ej: `lab_ana`, `lab_juanp`.
3. Ejecuta el script completo. Deberías ver los conteos de filas al final (categorias 10, productos 80, clientes 100…).

> 🔑 **Cada vez que abras una conexión nueva**, ejecuta primero (con tu nombre):
> ```sql
> SET search_path TO lab_tunombre;
> ```
> Esto hace que `SELECT * FROM productos` apunte a **tu** copia de los datos.

> 📌 **Regla de oro del laboratorio:** TODO tu código (procedimientos, funciones y triggers) debe crearse **dentro de tu esquema**. Si configuraste bien el `search_path`, esto pasa automáticamente. Nunca trabajes sobre `public`: es la plantilla compartida de solo lectura.

---

## 📋 Estructura de datos disponible

Tu esquema tiene 8 tablas ya pobladas:

| Tabla | Descripción | Columnas principales |
|---|---|---|
| `categorias` | Categorías de productos | id, nombre, activa |
| `productos` | Catálogo | id, nombre, precio, costo, stock, stock_minimo, categoria_id, activo |
| `clientes` | Clientes | id, nombre, email, telefono |
| `ventas` | Cabecera de venta | id, cliente_id, fecha, total, estado |
| `detalle_ventas` | Líneas de cada venta | id, venta_id, producto_id, cantidad, precio_unitario, subtotal |
| `historial_precios` | Cambios de precio | id, producto_id, precio_anterior, precio_nuevo, fecha |
| `alertas` | Alertas de inventario | id, producto_id, tipo, mensaje, resuelta |
| `auditoria` | Registro de cambios | id, tabla, operacion, datos_anteriores, datos_nuevos |

---

# 🟢 PARTE A — Procedimientos almacenados (15 pts)
### Tema: Día 1

### A1 · Ajuste de precios por categoría (8 pts)

Crea un procedimiento **`ajustar_precios_categoria`** que reciba el `id` de una categoría y un porcentaje, y aumente el precio de todos los productos de esa categoría en ese porcentaje.

**Requisitos:**
- Parámetros: `p_categoria_id INT`, `p_porcentaje DECIMAL`.
- Debe actualizar el campo `updated_at` de los productos modificados a la fecha actual.
- Debe imprimir con `RAISE NOTICE` cuántos productos fueron afectados.

**Criterio de aceptación:**
```sql
SELECT id, nombre, precio FROM productos WHERE categoria_id = 1 LIMIT 1;
CALL ajustar_precios_categoria(1, 10);  -- +10%
SELECT id, nombre, precio FROM productos WHERE categoria_id = 1 LIMIT 1;
-- ✅ El NOTICE debe indicar el número de productos actualizados.
```

---

### A2 · Registrar cliente con salida (7 pts)

Crea un procedimiento **`registrar_cliente`** que inserte un nuevo cliente y **devuelva el id generado** mediante un parámetro de salida.

**Requisitos:**
- Parámetros: `p_nombre VARCHAR`, `p_email VARCHAR`, `p_telefono VARCHAR`, e `INOUT p_nuevo_id INT`.
- El `id` del cliente recién creado debe quedar en `p_nuevo_id`.

**Criterio de aceptación:**
```sql
CALL registrar_cliente('Laura Gómez', 'laura.gomez@correo.com', '3101234567', NULL);
SELECT * FROM clientes WHERE email = 'laura.gomez@correo.com';
-- ✅ El cliente debe existir y el CALL debe devolver su id.
```

> 💡 **Pista:** Los procedimientos no tienen `RETURNS`, pero un parámetro `INOUT` puede devolver un valor. Usa `RETURNING id INTO p_nuevo_id` después del INSERT.

---

# 🟡 PARTE B — Procedimientos avanzados (25 pts)
### Tema: Día 2 (variables, control de flujo, manejo de errores, transacciones)

### B1 · Procesar una venta completa (15 pts)

Este es el corazón del laboratorio. Crea un procedimiento **`procesar_venta`** que registre una venta con varios productos, de forma **transaccional y robusta**.

**Requisitos:**
- Parámetros: `p_cliente_id INT`, `p_producto_ids INT[]`, `p_cantidades INT[]` (dos arrays paralelos: el producto `i` se vende en la cantidad `i`).
- Validaciones **obligatorias** (usa `RAISE EXCEPTION` con mensajes claros):
  1. El cliente debe existir.
  2. Los dos arrays deben tener la misma longitud.
  3. Cada producto debe existir y estar activo.
  4. Debe haber **stock suficiente** de cada producto **antes** de tocar nada.
- Comportamiento:
  1. Crea la cabecera en `ventas`.
  2. Por cada producto: inserta la línea en `detalle_ventas` (con su `precio_unitario` y `subtotal`) y descuenta el `stock`.
  3. Actualiza el `total` de la venta con la suma real de los subtotales.
- **Transacción:** si algo falla a mitad de camino, **NADA** debe quedar registrado. Usa el control de transacciones visto en clase.

**Criterio de aceptación:**
```sql
CALL procesar_venta(1, ARRAY[3, 5], ARRAY[2, 1]);   -- ✅ venta válida
CALL procesar_venta(1, ARRAY[3], ARRAY[999999]);    -- ✅ stock insuficiente → EXCEPTION, no registra nada
CALL procesar_venta(99999, ARRAY[3], ARRAY[1]);     -- ✅ cliente inexistente → EXCEPTION
SELECT * FROM ventas ORDER BY id DESC LIMIT 3;
```

> 💡 **Pistas:**
> - Recorre los arrays con `FOR i IN 1..array_length(p_producto_ids, 1) LOOP`.
> - Valida TODO el stock primero; solo si todo pasa, haz los descuentos.
> - `COMMIT` y `ROLLBACK` solo funcionan dentro de un `PROCEDURE`, no en funciones.

---

### B2 · Reabastecimiento inteligente (10 pts)

Crea un procedimiento **`reabastecer_bajo_stock`** que recorra todos los productos cuyo `stock` esté **por debajo o igual** a su `stock_minimo` y los reabastezca hasta un nivel objetivo.

**Requisitos:**
- Parámetro: `p_nivel_objetivo INT`.
- Solo reabastece productos **activos** cuyo `stock <= stock_minimo`.
- Si el `p_nivel_objetivo` es menor que el `stock_minimo` de un producto, **omite** ese producto y muestra un `RAISE NOTICE` explicando por qué.
- Al final, muestra un `RAISE NOTICE` con el total de productos reabastecidos.

**Criterio de aceptación:**
```sql
UPDATE productos SET stock = 2 WHERE id IN (1, 2, 3);
CALL reabastecer_bajo_stock(50);
SELECT id, nombre, stock FROM productos WHERE id IN (1,2,3);
-- ✅ Los productos 1,2,3 deben quedar con stock 50 (si su stock_minimo <= 50).
```

> 💡 **Pista:** Usa un `FOR ... IN (SELECT ...) LOOP` para recorrer los productos bajo mínimo.

---

# 🔵 PARTE C — Funciones (25 pts)
### Tema: Día 3 (escalares, de tabla, volatilidad)

### C1 · Funciones escalares de cálculo (9 pts)

Crea **dos** funciones escalares:

**`calcular_margen(p_precio, p_costo)`** → devuelve el % de margen: `((precio - costo) / precio) * 100`. Maneja división por cero. Debe ser `IMMUTABLE`.

**`valor_inventario_producto(p_producto_id)`** → devuelve `precio * stock` del producto. Si no existe, devuelve 0. Debe ser `STABLE`.

**Criterio de aceptación:**
```sql
SELECT calcular_margen(100000, 60000);      -- ✅ 40.00
SELECT calcular_margen(0, 0);               -- ✅ 0 (no explota)
SELECT valor_inventario_producto(1);        -- ✅ precio*stock del producto 1
SELECT valor_inventario_producto(99999);    -- ✅ 0
```

> 💡 **Pista:** `calcular_margen` no lee tablas → IMMUTABLE. `valor_inventario_producto` lee la tabla productos → STABLE.

---

### C2 · Función de tabla — Reporte de inventario (10 pts)

Crea una función **`reporte_inventario(p_categoria_id INT DEFAULT NULL)`** que devuelva el estado del inventario.

**Requisitos:**
- Si `p_categoria_id` es `NULL`, devuelve todos los productos; si tiene valor, filtra por esa categoría.
- Columnas: `producto`, `categoria`, `stock`, `estado_stock` (`'SIN STOCK'` si es 0, `'BAJO'` si `<= stock_minimo`, `'OK'` si no), `margen` (usa `calcular_margen`), `valor_bodega` (usa `valor_inventario_producto`).
- Ordenada por `valor_bodega` descendente.

**Criterio de aceptación:**
```sql
SELECT * FROM reporte_inventario();
SELECT * FROM reporte_inventario(2);
SELECT * FROM reporte_inventario() WHERE estado_stock <> 'OK';
```

> 💡 **Pista:** Usa `RETURNS TABLE(...)` con nombres que NO choquen con columnas reales (usa `producto`, no `nombre`). Reutiliza tus funciones de C1.

---

### C3 · Función de tabla — Ranking de clientes (6 pts)

Crea una función **`top_clientes(p_limite INT DEFAULT 5)`** que devuelva los clientes que más han gastado (solo ventas `COMPLETADA`).

**Requisitos:**
- Columnas: `cliente`, `num_compras`, `total_gastado`.
- Ordenada por `total_gastado` descendente, limitada a `p_limite`.

**Criterio de aceptación:**
```sql
SELECT * FROM top_clientes();     -- top 5
SELECT * FROM top_clientes(10);   -- top 10
```

---

# 🔴 PARTE D — Triggers (20 pts)
### Tema: Día 4 (BEFORE/AFTER, NEW/OLD/TG_OP, auditoría, validación automática)

> **Concepto clave:** un trigger es código que se ejecuta **automáticamente** cuando alguien hace un `INSERT`, `UPDATE` o `DELETE`. Cada trigger necesita **dos** objetos: una **función trigger** (que devuelve `TRIGGER`) y el **trigger** que la engancha a la tabla. Estos triggers trabajarán junto con tus procedimientos: cuando `procesar_venta` descuente stock, tus triggers reaccionarán solos.

### D1 · Validación y normalización automática (7 pts)

Crea una función trigger **`fn_validar_producto`** y su trigger **`trg_validar_producto`** que se ejecute `BEFORE INSERT OR UPDATE` en `productos`.

**Requisitos:**
- Validar (lanzar `RAISE EXCEPTION` si falla): `precio > 0`, `costo > 0`, `stock >= 0`, y `nombre` con al menos 3 caracteres.
- Normalizar: aplicar `INITCAP(TRIM(NEW.nombre))` al nombre.
- Setear `NEW.updated_at = CURRENT_TIMESTAMP`.
- Retornar `NEW`.

**Criterio de aceptación:**
```sql
-- ❌ Debe fallar (precio negativo)
INSERT INTO productos (nombre, precio, costo, stock, categoria_id)
VALUES ('Producto Test', -100, 50, 10, 1);

-- ❌ Debe fallar (nombre muy corto)
INSERT INTO productos (nombre, precio, costo, stock, categoria_id)
VALUES ('ab', 100000, 60000, 10, 1);

-- ✅ Debe pasar y normalizar el nombre a "Mouse Gamer Test"
INSERT INTO productos (nombre, precio, costo, stock, categoria_id)
VALUES ('   mouse gamer test   ', 100000, 60000, 10, 1);
SELECT nombre, updated_at FROM productos WHERE nombre ILIKE '%gamer test%';
```

> 💡 **Pista:** En triggers `BEFORE`, modificar `NEW.campo` cambia el valor que se guardará. Retorna `NEW` para permitir la operación.

---

### D2 · Auditoría automática (7 pts)

Crea una función trigger **`fn_auditar_producto`** y su trigger **`trg_auditar_producto`** que se ejecute `AFTER INSERT OR UPDATE OR DELETE` en `productos` y registre cada cambio en la tabla `auditoria`.

**Requisitos:**
- Usar `TG_OP` para saber qué operación fue.
- Guardar los datos anteriores (`OLD`) y nuevos (`NEW`) como **JSONB** usando `to_jsonb()`.
- En INSERT: `datos_anteriores` es NULL. En DELETE: `datos_nuevos` es NULL.
- Retornar el valor adecuado (`NEW` para INSERT/UPDATE, `OLD` para DELETE).

**Criterio de aceptación:**
```sql
UPDATE productos SET precio = precio + 1000 WHERE id = 5;
DELETE FROM productos WHERE id = 80;   -- si no tiene ventas asociadas
SELECT operacion, datos_anteriores, datos_nuevos
FROM auditoria WHERE tabla = 'productos' ORDER BY id DESC LIMIT 3;
-- ✅ Deben aparecer los registros con JSONB válido.
```

> 💡 **Pista:** `to_jsonb(NEW)` convierte toda la fila a JSONB de una. Usa un `IF TG_OP = 'DELETE' THEN ... END IF;` para decidir qué retornar.

---

### D3 · Alertas de stock automáticas (6 pts)

Crea una función trigger **`fn_alerta_stock`** y su trigger **`trg_alerta_stock`** que se ejecute `AFTER UPDATE` en `productos` y genere alertas cuando el stock quede crítico.

**Requisitos:**
- Usa la cláusula `WHEN` del trigger para dispararse **solo cuando el stock cambió** (`OLD.stock IS DISTINCT FROM NEW.stock`).
- Si `NEW.stock = 0` → inserta en `alertas` con `tipo = 'SIN_STOCK'`.
- Si `NEW.stock <= NEW.stock_minimo` (pero > 0) → inserta en `alertas` con `tipo = 'STOCK_BAJO'`.
- El `mensaje` debe construirse con `FORMAT()` e incluir el nombre del producto y el stock actual.

**Criterio de aceptación:**
```sql
UPDATE productos SET stock = 3 WHERE id = 9;   -- dispara STOCK_BAJO (si stock_minimo >= 3)
UPDATE productos SET stock = 0 WHERE id = 9;   -- dispara SIN_STOCK
SELECT * FROM alertas WHERE producto_id = 9 ORDER BY id DESC;

-- 🔗 Integración: procesa una venta y observa cómo se generan alertas SOLAS
CALL procesar_venta(1, ARRAY[9], ARRAY[5]);
SELECT * FROM alertas ORDER BY id DESC LIMIT 5;
```

> 💡 **Pista:** La cláusula `WHEN (...)` va en el `CREATE TRIGGER`, no dentro de la función. Ejemplo: `CREATE TRIGGER ... WHEN (OLD.stock IS DISTINCT FROM NEW.stock) EXECUTE FUNCTION ...`.

---

# 🟣 PARTE E — Reto integrador (15 pts)

Combina procedimientos, funciones **y** triggers en una sola solución.

Crea una función de tabla **`resumen_ventas_dia(p_fecha DATE)`** y un procedimiento **`cerrar_dia_ventas`**:

**Requisitos de `resumen_ventas_dia(p_fecha)`:**
- Devuelve una fila con: `total_dia` (suma de totales de ventas COMPLETADAS de esa fecha), `num_ventas`, `ticket_promedio`.

**Requisitos de `cerrar_dia_ventas`:**
- No recibe parámetros (usa la fecha actual).
- Llama a `resumen_ventas_dia(CURRENT_DATE)` para obtener el resumen.
- Inserta ese resumen en `auditoria` con `operacion = 'CIERRE_DIA'` y los datos en JSONB.
- Si no hubo ventas en el día, lanza un `RAISE NOTICE` (no un error) y no inserta nada.

**Criterio de aceptación:**
```sql
-- Genera un par de ventas de hoy con procesar_venta, luego:
CALL cerrar_dia_ventas();
SELECT * FROM auditoria WHERE operacion = 'CIERRE_DIA' ORDER BY id DESC LIMIT 1;
-- ✅ Debe contener un JSONB con total_dia, num_ventas y ticket_promedio.
```

> 💡 **Pista:** Este reto evalúa que un procedimiento **consuma** una función de tabla y persista el resultado. Además, mientras generas las ventas de prueba, tus triggers de la Parte D estarán registrando auditoría y alertas en paralelo — así se ve el sistema completo funcionando junto.

---

## ✅ Autoevaluación

Antes de entregar, corre el script **`99-autoevaluacion.sql`** (incluido). Verifica que:

| # | Objeto | Existe | Funciona |
|---|---|---|---|
| A1 | `ajustar_precios_categoria` | ☐ | ☐ |
| A2 | `registrar_cliente` | ☐ | ☐ |
| B1 | `procesar_venta` | ☐ | ☐ |
| B2 | `reabastecer_bajo_stock` | ☐ | ☐ |
| C1 | `calcular_margen` + `valor_inventario_producto` | ☐ | ☐ |
| C2 | `reporte_inventario` | ☐ | ☐ |
| C3 | `top_clientes` | ☐ | ☐ |
| D1 | `fn_validar_producto` + `trg_validar_producto` | ☐ | ☐ |
| D2 | `fn_auditar_producto` + `trg_auditar_producto` | ☐ | ☐ |
| D3 | `fn_alerta_stock` + `trg_alerta_stock` | ☐ | ☐ |
| E | `resumen_ventas_dia` + `cerrar_dia_ventas` | ☐ | ☐ |

---

## 📊 Rúbrica de evaluación (100 pts)

| Criterio | Puntos |
|---|---|
| **Parte A** — Procedimientos básicos funcionan según criterios | 15 |
| **Parte B** — Procedimientos avanzados con validaciones, transacciones y manejo de errores | 25 |
| **Parte C** — Funciones escalares y de tabla con volatilidad correcta | 25 |
| **Parte D** — Triggers: validación, auditoría y alertas automáticas | 20 |
| **Parte E** — Reto integrador (procedimiento + función + triggers en acción) | 15 |
| **Descuentos** | |
| — Trabajaste en `public` en vez de tu esquema | −20 |
| — Falta manejo de errores donde se pidió | −5 c/u |
| — Trigger sin la cláusula `WHEN` donde se pidió (D3) | −3 |
| — Código sin validaciones exigidas | −5 c/u |

**Puntos extra (hasta +10):**
- +5 — Todas tus funciones tienen la volatilidad correctamente declarada.
- +5 — Agregaste validaciones o casos borde no exigidos pero razonables (documéntalos con comentarios).

---

## 📤 Entrega

1. Un archivo **`laboratorio_TUNOMBRE.sql`** que contenga:
   - Todos tus `CREATE PROCEDURE`, `CREATE FUNCTION` y `CREATE TRIGGER`.
   - Al final, comentado, el resultado de tu autoevaluación.
2. Súbelo a la plataforma / repositorio indicado por tu instructor.
3. Fecha límite: la que indique tu instructor.

> **Nota de honestidad académica:** El laboratorio es individual. Puedes consultar la documentación de PostgreSQL y tus guías de clase, pero el código debe ser tuyo. Copiar el esquema de otro coder se nota (literalmente, está en otro esquema 😉).

---

## 📚 Recursos

- Guías de clase Días 1, 2, 3 y 4.
- Documentación oficial: https://www.postgresql.org/docs/current/plpgsql-trigger.html
- Funciones útiles: `FORMAT()`, `to_jsonb()`, `jsonb_build_object()`, `array_length()`, `COALESCE()`, `INITCAP()`, `TG_OP`, `IS DISTINCT FROM`.

**¡Éxitos! 🚀**
