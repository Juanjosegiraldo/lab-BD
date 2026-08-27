# TechStore — Procedures, Functions and Triggers (PostgreSQL)

Business rules for a small store implemented inside the database with PL/pgSQL:
stored procedures, scalar and table functions, and triggers for validation,
auditing and stock alerts.

The full assignment is in [`laboratorio-autonomo-semana1.md`](laboratorio-autonomo-semana1.md).

## Requirements

- **PostgreSQL 12 or newer.** `CALL`, `COMMIT` inside a procedure and
  `CREATE PROCEDURE` need at least version 11.
- **A SQL client**, either one:
  - `psql` (comes with the PostgreSQL client package), or
  - a GUI such as [DBeaver](https://dbeaver.io/), TablePlus or DataGrip.

No extensions, drivers or extra libraries are needed: PL/pgSQL ships with
PostgreSQL by default.

Installing the client only:

```bash
# Debian / Ubuntu
sudo apt install postgresql-client

# macOS
brew install libpq

# Windows: install the official PostgreSQL package and pick "Command Line Tools"
```

## Connecting

The lab uses a shared database. **Credentials are not stored in this repository.**
Copy the template and fill it with the values given by your instructor:

```bash
cp .env.example .env
# edit .env and set DATABASE_URL
```

`.env` is listed in `.gitignore`, so it never gets committed. Load it and
connect with `psql`:

```bash
source .env
psql "$DATABASE_URL"
```

In DBeaver, open the **SSL** tab of the connection, tick **Use SSL** and set
`SSL mode` to `require`, otherwise the connection is refused.

> Keep **auto-commit enabled** (it is the default in psql and DBeaver).
> `procesar_venta` calls `COMMIT`, which is only allowed when the client is not
> already inside an open transaction.

## Setup

Every developer works in their own schema so nobody overwrites anyone else's
data. Pick a name and replace the placeholder everywhere:

```bash
# Linux / macOS: replace lab_tunombre with your schema name in all scripts
sed -i 's/lab_tunombre/lab_ana/g' *.sql
```

On Windows, use the find-and-replace of your editor over the four `.sql` files.

Then run the scripts **in this order**:

| # | File | What it does |
|---|---|---|
| 1 | `00-setup-mi-esquema.sql` | Creates your schema and copies the TechStore data into it. Run once. |
| 2 | `01-solucion.sql` | Creates all procedures, functions and triggers. |
| 3 | `02-pruebas.sql` | Runs the acceptance tests of each requirement. |
| 4 | `99-autoevaluacion.sql` | Checks that the 13 objects and 3 triggers exist. |

From the terminal:

```bash
psql "$DATABASE_URL" -f 00-setup-mi-esquema.sql
psql "$DATABASE_URL" -f 01-solucion.sql
psql "$DATABASE_URL" -f 02-pruebas.sql
psql "$DATABASE_URL" -f 99-autoevaluacion.sql
```

`00-setup-mi-esquema.sql` drops and recreates the schema, so running it again
wipes your data.

Every new session starts with the default `search_path`, so run this first if
you are typing queries by hand:

```sql
SET search_path TO lab_ana;
```

## What is implemented

### Procedures

| Name | Description |
|---|---|
| `ajustar_precios_categoria(categoria_id, porcentaje)` | Raises the price of a whole category and reports how many rows changed. |
| `registrar_cliente(nombre, email, telefono, INOUT nuevo_id)` | Inserts a customer and returns the generated id. |
| `procesar_venta(cliente_id, producto_ids[], cantidades[])` | Registers a sale with several products. Validates customer, products, stock and array lengths before writing; on error nothing is stored. |
| `reabastecer_bajo_stock(nivel_objetivo)` | Refills active products at or below their minimum stock, skipping those whose minimum is above the target. |
| `cerrar_dia_ventas()` | Stores today's sales summary in `auditoria` as JSONB. |

### Functions

| Name | Volatility | Description |
|---|---|---|
| `calcular_margen(precio, costo)` | `IMMUTABLE` | Profit margin as a percentage, safe against division by zero. |
| `valor_inventario_producto(producto_id)` | `STABLE` | `precio * stock`, or 0 if the product does not exist. |
| `reporte_inventario(categoria_id DEFAULT NULL)` | `STABLE` | Inventory table with stock status, margin and warehouse value. |
| `top_clientes(limite DEFAULT 5)` | `STABLE` | Highest spending customers, completed sales only. |
| `resumen_ventas_dia(fecha)` | `STABLE` | Day total, number of sales and average ticket. |

### Triggers on `productos`

| Trigger | When | Description |
|---|---|---|
| `trg_validar_producto` | `BEFORE INSERT OR UPDATE` | Rejects invalid price, cost, stock or name, trims and capitalises the name and refreshes `updated_at`. |
| `trg_auditar_producto` | `AFTER INSERT OR UPDATE OR DELETE` | Writes the old and new row into `auditoria` as JSONB. |
| `trg_alerta_stock` | `AFTER UPDATE` (only when `stock` changed) | Inserts a `SIN_STOCK` or `STOCK_BAJO` alert. |

The three parts work together: `procesar_venta` discounts stock, and the
triggers record the audit trail and raise the alerts on their own.

## Files

```
00-setup-mi-esquema.sql          schema creation and data copy
01-solucion.sql                  procedures, functions and triggers
02-pruebas.sql                   acceptance tests
99-autoevaluacion.sql            existence check for the required objects
laboratorio-autonomo-semana1.md  assignment statement
```
