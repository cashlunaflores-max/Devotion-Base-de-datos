# Unidad 2 – Data Warehouse y BI

Modelo analítico (OLAP) del sistema de importación y venta **Devotion**. Toma los datos del modelo transaccional (OLTP, carpeta `oltp/`) y los reorganiza en un Data Warehouse en PostgreSQL para responder preguntas de negocio: **cuánto se vende, con qué margen, qué proveedores cumplen, cuánto stock hay y dónde se pierde dinero.**

Todo vive en un esquema propio llamado `dw`, dentro de la misma base de datos del OLTP, de modo que la carga es un `SELECT` directo entre esquemas, sin herramientas externas.

---

## Arquitectura

Los datos pasan por tres capas (arquitectura medallón):
**CAPAS**
- **Bronce:** Copia cruda de las tablas OLTP
- **Plata:** Datos limpidos y con tipos corregidos
- **Oro:** Dimensiones y tablas de hechos

- **Moneda base:** USD. La conversión a BOB se hace en las vistas con la tasa de cambio histórica.
- **Dimensión de tiempo compartida:**(`dim_tiempo`) para todas las estrellas, lo que permite cruzar compras, inventario y ventas 
- **Registro de cargas:** en `dw.log_etl` 
- **auditoría:** automática en `dw.resultado_auditoria`.

---

## Contenido de la carpeta

| Carpeta | Script | Qué construye |
| --- | --- | --- |
| `olapVentas/` | `A_nucleo_ventas.sql` | Esquema `dw`, capa bronce, núcleo compartido (`dim_tiempo`, `dim_sede`, `dim_producto`, `log_etl`) y la estrella de **ventas** (`fact_ventas`). |
| `olapComprasCostos/` | `C_compras_costos_inventario_reservas.sql` | Estrellas de **compras, costos, inventario, kardex, traslados, precios y reservas**. |
| `olapReclamos/` | `B_recepcion_reclamos.sql` | Estrellas de **recepción de mercadería y reclamos** (calidad, demoras, cumplimiento). |
| `olapReportes/` | `D_reportes_auditoria_mineria.sql` | Reportes OLAP, **auditoría** de calidad de datos, vistas de **minería** y el orquestador `etl_todo()`. |

En total son 11 tablas de hechos y 16 dimensiones.

---

## Requisitos

- PostgreSQL 14 o superior.
- El OLTP ya creado en el esquema `public`: tablas y procedimientos de la carpeta `oltp/`.
- Opcional, para ver datos en los reportes: cargar los datos de prueba del documento de pruebas del OLTP.

---

## Orden de ejecución

Los scripts dependen unos de otros, así que se ejecutan en este orden exacto:

| Paso | Qué hacer |
| --- | --- |
| 1 | Ejecutar `olapVentas/A_nucleo_ventas.sql` |
| 2 | Ejecutar `olapComprasCostos/C_compras_costos_inventario_reservas.sql` |
| 3 | Ejecutar `olapReclamos/B_recepcion_reclamos.sql` |
| 4 | Ejecutar `olapReportes/D_reportes_auditoria_mineria.sql` |
| 5 | Cargar todo el Data Warehouse: `CALL dw.etl_todo();` |
| 6 | Verificar: `SELECT * FROM dw.vw_aud_resumen;` y revisar `dw.log_etl` |

Para reinstalar desde cero (por ejemplo, si ya existía una versión anterior del DW):

```sql
DROP SCHEMA dw CASCADE;
-- y repetir los pasos 1 al 5
```

La carga es repetible: se puede volver a ejecutar `CALL dw.etl_todo();` cada vez que cambie el OLTP.

---

## Verificación después de la carga

```sql
-- 1. Auditoría general
SELECT * FROM dw.vw_aud_resumen;

-- 2. Bitácora de la carga
SELECT * FROM dw.log_etl ORDER BY id_log;

-- 3. Conciliación contra el OLTP
SELECT SUM(monto_total_usd) FROM public.venta;
SELECT SUM(total_linea_usd) FROM dw.fact_ventas;
```

---

## Capacidades OLAP incluidas

| Técnica | Objeto | Qué muestra |
| --- | --- | --- |
| ROLLUP | `vw_olap_rollup_tiempo` | Año > semestre > trimestre > mes con subtotales. |
| CUBE | `vw_olap_cube_anio_sede_categoria` | Todas las combinaciones de año, sede y categoría. |
| Pivot | `vw_olap_pivot_tienda_trimestre` | Tiendas en columnas y trimestres en filas. |
| Parametrizado | `fn_rpt_ventas_periodo(nivel, desde, hasta, sede)` | Un mismo reporte a nivel año, semestre, trimestre, mes, semana o día. |
| Pareto / ABC | `fn_rpt_pareto_productos` | Productos que explican el 80 % de la venta. |
| RFM | `fn_rpt_rfm` | Segmentación de clientes (campeón, leal, en riesgo, etc.). |
| Scorecard | `fn_rpt_scorecard_proveedor` | Puntaje de proveedor: 40 % cumplimiento, 30 % sin daño, 30 % sin demora. |
| KPIs | `fn_kpis_gerenciales(año)` | 19 indicadores gerenciales del año. |
| Drill-across | `vw_rpt_ciclo_compra_a_venta`, `vw_rpt_rentabilidad_proveedor_semestre` | Compras, inventario y ventas unidos por dimensiones conformadas. |
| Canasta | `vw_rpt_canasta_categorias` | Categorías que se compran juntas. |

Además hay vistas de reporte por módulo (prefijo `vw_rpt_`), por ejemplo ventas por mes, tienda, vendedor y producto, margen, rotación, stock actual, kardex, reclamos por proveedor y calidad de recepciones.

---

## Auditoría de calidad de datos

El procedimiento `dw.p_auditoria_dw()` ejecuta **40 verificaciones** y guarda el resultado en `dw.resultado_auditoria`. La vista `dw.vw_aud_resumen` las resume con estado `OK`, `ALERTA` o `ERROR`.

| Serie | Qué revisa |
| --- | --- |
| `X` | Conciliación entre OLTP y DW (¿el ETL perdió o duplicó datos?). |
| `V` | Ventas: cuadre, fechas, descuentos, ventas bajo costo, vendedor de otra sede. |
| `C` | Compras: cuadre y compras estancadas. |
| `I` | Inventario: stock negativo, ítems bloqueados, estados inconsistentes. |
| `K` | Costos y precios: precio bajo el costo, precio sin fijar, conciliación de costos. |
| `Q` | Recepciones y reclamos: transiciones inválidas, reclamos vencidos, recepciones huérfanas. |
| `R` | Reservas activas vencidas. |

Cada verificación con alerta tiene una vista de detalle (columna `vista_detalle`) que lista los registros afectados. Las de la serie `X` no tienen vista de detalle porque comparan totales entre el OLTP y el DW.

---

## Minería de datos

Vistas preparadas para análisis posterior o para conectar a una herramienta de BI:

- `vw_min_serie_ventas_mensual`: serie temporal de ventas.
- `vw_min_clientes`: características de clientes (base para segmentación).
- `vw_min_canasta`: productos y categorías comprados juntos.
- `vw_min_compras_riesgo`: compras con indicadores de riesgo.

---

## Conexión con Power BI

Las vistas `vw_rpt_*`, `vw_olap_*` y `vw_min_*` se pueden importar directamente desde PostgreSQL. Para armar el modelo, relacionar cada tabla de hechos con sus dimensiones (`dim_tiempo`, `dim_sede`, `dim_producto`, etc.) por las llaves que comparten.

---

## Pruebas realizadas

La cadena completa se probó desde cero sobre una base nueva: tablas y procedimientos del OLTP, datos de prueba, scripts A, C, B y D, y `CALL dw.etl_todo()`.