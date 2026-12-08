-- ============================================================================
-- DATA WAREHOUSE v2 - REPORTES AVANZADOS, AUDITORÍA INTEGRAL, CAPA DE MINERÍA Y ORQUESTADOR
-- Requiere: scripts A, C y B ya ejecutados.
-- Aquí se demuestra el poder del DW: operaciones OLAP (roll-up, cube, drill-down, slice),
-- consultas que CRUZAN estrellas por dimensiones conformadas (drill-across), conciliación
-- OLTP vs DW y vistas de características para minería de datos.
-- ============================================================================
-- ============================================================================
-- 1. OPERACIONES OLAP CLÁSICAS (vistas)
-- ============================================================================
-- 1.1 ROLL-UP en la jerarquía de tiempo: año > semestre > trimestre > mes, con subtotales
--     (drill-down = leer de arriba hacia abajo; roll-up = de abajo hacia arriba)
CREATE OR REPLACE VIEW dw.vw_olap_rollup_tiempo AS
SELECT CASE GROUPING(dt.anio, dt.semestre, dt.trimestre, dt.mes)
            WHEN 15 THEN 'TOTAL GENERAL' WHEN 7 THEN 'Año' WHEN 3 THEN 'Semestre'
            WHEN 1 THEN 'Trimestre' ELSE 'Mes' END AS nivel,
       dt.anio, dt.semestre, dt.trimestre, dt.mes,
       COUNT(DISTINCT f.id_venta) AS facturas, SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(COALESCE(f.utilidad_linea_usd,0)),2) AS utilidad_usd,
       ROUND(100.0*SUM(COALESCE(f.utilidad_linea_usd,0))/NULLIF(SUM(f.total_linea_usd),0),2) AS margen_pct
FROM dw.fact_ventas f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
GROUP BY ROLLUP (dt.anio, dt.semestre, dt.trimestre, dt.mes)
ORDER BY dt.anio NULLS LAST, dt.semestre NULLS LAST, dt.trimestre NULLS LAST, dt.mes NULLS LAST;
-- 1.2 CUBE: todas las combinaciones de Año x Tienda x Categoría (cada combinación + subtotales)
CREATE OR REPLACE VIEW dw.vw_olap_cube_anio_sede_categoria AS
SELECT COALESCE(dt.anio::TEXT,'Todos') AS anio,
       COALESCE(ds.nombre_sede,'Todas') AS tienda,
       COALESCE(dp.categoria,'Todas') AS categoria,
       COUNT(DISTINCT f.id_venta) AS facturas, SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(COALESCE(f.utilidad_linea_usd,0)),2) AS utilidad_usd
FROM dw.fact_ventas f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
GROUP BY CUBE (dt.anio, ds.nombre_sede, dp.categoria)
ORDER BY 1,2,3;
-- 1.3 PIVOT: ventas por tienda con un trimestre por columna (SLICE sobre un año se hace con WHERE)
CREATE OR REPLACE VIEW dw.vw_olap_pivot_tienda_trimestre AS
SELECT dt.anio, ds.nombre_sede AS tienda,
       ROUND(SUM(f.total_linea_usd) FILTER (WHERE dt.trimestre=1),2) AS t1_usd,
       ROUND(SUM(f.total_linea_usd) FILTER (WHERE dt.trimestre=2),2) AS t2_usd,
       ROUND(SUM(f.total_linea_usd) FILTER (WHERE dt.trimestre=3),2) AS t3_usd,
       ROUND(SUM(f.total_linea_usd) FILTER (WHERE dt.trimestre=4),2) AS t4_usd,
       ROUND(SUM(f.total_linea_usd),2) AS total_anio_usd
FROM dw.fact_ventas f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
GROUP BY dt.anio, ds.nombre_sede ORDER BY dt.anio, total_anio_usd DESC;
-- ============================================================================
-- 2. FUNCIONES DE REPORTE PARAMETRIZADAS (se llaman con SELECT * FROM dw.fn_...)
-- ============================================================================
-- 2.1 Ventas por periodo con comparativos.
--     p_nivel: 'anio' | 'semestre' | 'trimestre' | 'mes' | 'semana' | 'dia'
--     Ejemplos:  SELECT * FROM dw.fn_rpt_ventas_periodo('semestre');
--                SELECT * FROM dw.fn_rpt_ventas_periodo('mes','2026-01-01','2026-12-31', 2);
CREATE OR REPLACE FUNCTION dw.fn_rpt_ventas_periodo(
  p_nivel TEXT DEFAULT 'semestre', p_desde DATE DEFAULT NULL, p_hasta DATE DEFAULT NULL,
  p_id_sede INT DEFAULT NULL)
RETURNS TABLE (periodo TEXT, facturas BIGINT, unidades BIGINT, clientes BIGINT,
               ventas_usd NUMERIC, costo_usd NUMERIC, utilidad_usd NUMERIC, margen_pct NUMERIC,
               ticket_promedio_usd NUMERIC, var_periodo_anterior_pct NUMERIC,
               var_mismo_periodo_anio_anterior_pct NUMERIC)
LANGUAGE plpgsql STABLE AS $$
BEGIN
  IF p_nivel NOT IN ('anio','semestre','trimestre','mes','semana','dia') THEN
    RAISE EXCEPTION 'Nivel "%" no válido. Use: anio, semestre, trimestre, mes, semana o dia.', p_nivel;
  END IF;
  RETURN QUERY
  WITH base AS (
    SELECT CASE p_nivel WHEN 'anio' THEN dt.anio::TEXT WHEN 'semestre' THEN dt.anio_semestre
                        WHEN 'trimestre' THEN dt.anio_trimestre WHEN 'mes' THEN dt.anio_mes
                        WHEN 'semana' THEN dt.anio::TEXT||'-W'||LPAD(dt.semana_iso::TEXT,2,'0')
                        ELSE dt.fecha::TEXT END AS per,
           CASE p_nivel WHEN 'anio' THEN 1 WHEN 'semestre' THEN dt.semestre WHEN 'trimestre' THEN dt.trimestre
                        WHEN 'mes' THEN dt.mes WHEN 'semana' THEN dt.semana_iso
                        ELSE dt.mes*100+dt.dia END AS sub,
           dt.anio AS yr,
           COUNT(DISTINCT f.id_venta) AS n_fact, SUM(f.cantidad) AS n_uni,
           COUNT(DISTINCT f.sk_cliente) AS n_cli,
           SUM(f.total_linea_usd) AS s_ventas, SUM(COALESCE(f.costo_unitario_usd,0)) AS s_costo,
           SUM(COALESCE(f.utilidad_linea_usd,0)) AS s_util
    FROM dw.fact_ventas f
    JOIN dw.dim_tiempo dt ON f.sk_tiempo = dt.sk_tiempo
    WHERE (p_desde IS NULL OR dt.fecha >= p_desde) AND (p_hasta IS NULL OR dt.fecha <= p_hasta)
      AND (p_id_sede IS NULL OR f.sk_sede = (SELECT s.sk_sede FROM dw.dim_sede s WHERE s.id_sede = p_id_sede))
    GROUP BY 1,2,3)
  SELECT b.per, b.n_fact, b.n_uni, b.n_cli, ROUND(b.s_ventas,2), ROUND(b.s_costo,2), ROUND(b.s_util,2),
         ROUND(100.0*b.s_util/NULLIF(b.s_ventas,0),2), ROUND(b.s_ventas/NULLIF(b.n_fact,0),2),
         ROUND(100.0*(b.s_ventas/NULLIF(LAG(b.s_ventas) OVER (ORDER BY b.per),0)-1),2),
         ROUND(100.0*(b.s_ventas/NULLIF(py.s_ventas,0)-1),2)
  FROM base b LEFT JOIN base py ON py.sub = b.sub AND py.yr = b.yr - 1
  ORDER BY b.per;
END; $$;
-- 2.2 Pareto 80/20 de productos (clase A = primeros 80% de las ventas, B = hasta 95%, C = resto)
CREATE OR REPLACE FUNCTION dw.fn_rpt_pareto_productos(p_desde DATE DEFAULT NULL, p_hasta DATE DEFAULT NULL)
RETURNS TABLE (ranking BIGINT, producto VARCHAR, categoria VARCHAR, unidades BIGINT,
               ventas_usd NUMERIC, utilidad_usd NUMERIC, participacion_pct NUMERIC,
               acumulado_pct NUMERIC, clase TEXT)
LANGUAGE sql STABLE AS $$
  WITH p AS (
    SELECT dp.nombre_producto AS prod, dp.categoria AS cat, SUM(f.cantidad) AS uni,
           SUM(f.total_linea_usd) AS ven, SUM(COALESCE(f.utilidad_linea_usd,0)) AS uti
    FROM dw.fact_ventas f
    JOIN dw.dim_producto dp ON f.sk_producto = dp.sk_producto
    JOIN dw.dim_tiempo dt ON f.sk_tiempo = dt.sk_tiempo
    WHERE (p_desde IS NULL OR dt.fecha >= p_desde) AND (p_hasta IS NULL OR dt.fecha <= p_hasta)
    GROUP BY dp.nombre_producto, dp.categoria),
  r AS (
    SELECT p.*, 100.0*p.ven/SUM(p.ven) OVER () AS part,
           100.0*SUM(p.ven) OVER (ORDER BY p.ven DESC, p.prod)/SUM(p.ven) OVER () AS acum
    FROM p)
  SELECT ROW_NUMBER() OVER (ORDER BY r.ven DESC, r.prod), r.prod::VARCHAR, r.cat::VARCHAR, r.uni,
         ROUND(r.ven,2), ROUND(r.uti,2), ROUND(r.part,2), ROUND(r.acum,2),
         CASE WHEN r.acum - r.part < 80 THEN 'A' WHEN r.acum - r.part < 95 THEN 'B' ELSE 'C' END
  FROM r ORDER BY 1;
$$;
-- 2.3 Segmentación RFM de clientes (Recencia, Frecuencia, Monto) con quintiles
CREATE OR REPLACE FUNCTION dw.fn_rpt_rfm(p_fecha_corte DATE DEFAULT CURRENT_DATE)
RETURNS TABLE (cliente VARCHAR, nit_ci VARCHAR, recencia_dias INT, frecuencia BIGINT, monto_usd NUMERIC,
               r_score INT, f_score INT, m_score INT, segmento TEXT)
LANGUAGE sql STABLE AS $$
  WITH c AS (
    SELECT dc.razon_social AS cli, dc.nit_ci AS nit, (p_fecha_corte - MAX(dt.fecha)) AS rec,
           COUNT(DISTINCT f.id_venta) AS frec, SUM(f.total_linea_usd) AS mon
    FROM dw.fact_ventas f
    JOIN dw.dim_cliente dc ON f.sk_cliente = dc.sk_cliente
    JOIN dw.dim_tiempo dt ON f.sk_tiempo = dt.sk_tiempo
    WHERE f.sk_cliente <> -1 AND dt.fecha <= p_fecha_corte
    GROUP BY dc.razon_social, dc.nit_ci),
  s AS (
    SELECT c.*, NTILE(5) OVER (ORDER BY c.rec DESC) AS rs, NTILE(5) OVER (ORDER BY c.frec) AS fs,
           NTILE(5) OVER (ORDER BY c.mon) AS ms FROM c)
  SELECT s.cli::VARCHAR, s.nit::VARCHAR, s.rec, s.frec, ROUND(s.mon,2), s.rs, s.fs, s.ms,
         CASE WHEN s.rs >= 4 AND s.fs >= 4 THEN 'Campeón'
              WHEN s.rs >= 3 AND s.fs >= 3 THEN 'Leal'
              WHEN s.rs >= 4 AND s.fs <= 2 THEN 'Nuevo / Prometedor'
              WHEN s.rs <= 2 AND s.fs >= 3 THEN 'En riesgo (comprador frecuente que se alejó)'
              WHEN s.rs <= 2 AND s.fs <= 2 THEN 'Perdido'
              ELSE 'Regular' END
  FROM s ORDER BY s.mon DESC;
$$;
-- 2.4 Scorecard de proveedor: CRUZA Compras + Recepciones + Reclamos + Ventas (drill-across)
--     Cada estrella se agrega por separado hasta el nivel proveedor y luego se unen: así no se duplican filas.
--     score = 40% cumplimiento + 30% (100 - % dañado) + 30% (100 - % recepciones con demora > 45 días)
CREATE OR REPLACE FUNCTION dw.fn_rpt_scorecard_proveedor(p_desde DATE DEFAULT NULL, p_hasta DATE DEFAULT NULL)
RETURNS TABLE (proveedor VARCHAR, compras BIGINT, compra_usd NUMERIC, unidades_compradas NUMERIC,
               pct_cumplimiento NUMERIC, pct_danado NUMERIC, dias_transito_prom NUMERIC, pct_demora NUMERIC,
               reclamos BIGINT, monto_reclamado_usd NUMERIC, unidades_vendidas BIGINT, ventas_usd NUMERIC,
               utilidad_usd NUMERIC, score_proveedor NUMERIC)
LANGUAGE sql STABLE AS $$
  WITH cmp AS (
    SELECT f.sk_proveedor, COUNT(DISTINCT f.id_compra) AS n, SUM(f.total_usd) AS usd, SUM(f.cantidad_unidades) AS uni
    FROM dw.fact_compra_detalle f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
    WHERE f.aprobado AND (p_desde IS NULL OR dt.fecha >= p_desde) AND (p_hasta IS NULL OR dt.fecha <= p_hasta)
    GROUP BY f.sk_proveedor),
  rec AS (
    SELECT f.sk_proveedor, 100.0*SUM(f.cantidad_recibida)/NULLIF(SUM(f.cantidad_esperada),0) AS cumpl,
           100.0*SUM(f.cantidad_danada)/NULLIF(SUM(f.cantidad_recibida),0) AS dan
    FROM dw.fact_recepcion_producto f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
    JOIN dw.dim_tipo_recepcion t ON t.sk_tipo_recepcion=f.sk_tipo_recepcion AND t.tipo_recepcion='Compra'
    WHERE (p_desde IS NULL OR dt.fecha >= p_desde) AND (p_hasta IS NULL OR dt.fecha <= p_hasta)
    GROUP BY f.sk_proveedor),
  trn AS (
    SELECT f.sk_proveedor, AVG(f.dias_transito) AS dias,
           100.0*AVG(CASE WHEN f.dias_transito > 45 THEN 1 ELSE 0 END) AS dem
    FROM dw.fact_recepcion f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
    JOIN dw.dim_tipo_recepcion t ON t.sk_tipo_recepcion=f.sk_tipo_recepcion AND t.tipo_recepcion='Compra'
    WHERE (p_desde IS NULL OR dt.fecha >= p_desde) AND (p_hasta IS NULL OR dt.fecha <= p_hasta)
    GROUP BY f.sk_proveedor),
  rcl AS (
    SELECT f.sk_proveedor, COUNT(*) AS n, SUM(f.monto_reclamado_usd) AS monto
    FROM dw.fact_reclamo f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
    WHERE (p_desde IS NULL OR dt.fecha >= p_desde) AND (p_hasta IS NULL OR dt.fecha <= p_hasta)
    GROUP BY f.sk_proveedor),
  vta AS (
    SELECT f.sk_proveedor, SUM(f.cantidad) AS uni, SUM(f.total_linea_usd) AS ven,
           SUM(COALESCE(f.utilidad_linea_usd,0)) AS uti
    FROM dw.fact_ventas f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
    WHERE (p_desde IS NULL OR dt.fecha >= p_desde) AND (p_hasta IS NULL OR dt.fecha <= p_hasta)
    GROUP BY f.sk_proveedor)
  SELECT dv.nombre_proveedor::VARCHAR, COALESCE(cmp.n,0), ROUND(COALESCE(cmp.usd,0),2), COALESCE(cmp.uni,0),
         ROUND(rec.cumpl,2), ROUND(rec.dan,2), ROUND(trn.dias,1), ROUND(trn.dem,2),
         COALESCE(rcl.n,0), ROUND(rcl.monto,2), COALESCE(vta.uni,0), ROUND(COALESCE(vta.ven,0),2),
         ROUND(COALESCE(vta.uti,0),2),
         ROUND(0.4*COALESCE(rec.cumpl,100) + 0.3*(100-COALESCE(rec.dan,0)) + 0.3*(100-COALESCE(trn.dem,0)),1)
  FROM dw.dim_proveedor dv
  LEFT JOIN cmp ON cmp.sk_proveedor=dv.sk_proveedor LEFT JOIN rec ON rec.sk_proveedor=dv.sk_proveedor
  LEFT JOIN trn ON trn.sk_proveedor=dv.sk_proveedor LEFT JOIN rcl ON rcl.sk_proveedor=dv.sk_proveedor
  LEFT JOIN vta ON vta.sk_proveedor=dv.sk_proveedor
  WHERE dv.sk_proveedor <> -1 AND (cmp.n IS NOT NULL OR vta.uni IS NOT NULL)
  ORDER BY 14 DESC;
$$;
-- 2.5 KPIs gerenciales de un año (una fila por indicador: ideal para tarjetas de Power BI)
CREATE OR REPLACE FUNCTION dw.fn_kpis_gerenciales(p_anio INT DEFAULT EXTRACT(YEAR FROM CURRENT_DATE)::INT)
RETURNS TABLE (orden INT, kpi TEXT, valor NUMERIC, unidad TEXT)
LANGUAGE sql STABLE AS $$
  WITH v AS (
    SELECT SUM(f.total_linea_usd) AS ven, SUM(COALESCE(f.utilidad_linea_usd,0)) AS uti,
           COUNT(DISTINCT f.id_venta) AS fac, SUM(f.cantidad) AS uni, COUNT(DISTINCT f.sk_cliente) AS cli,
           SUM(f.descuento_unitario_usd) AS dto, AVG(f.dias_desde_compra) AS dias_venta
    FROM dw.fact_ventas f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo WHERE dt.anio = p_anio),
  vp AS (
    SELECT SUM(f.total_linea_usd) AS ven FROM dw.fact_ventas f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
    WHERE dt.anio = p_anio - 1),
  rc AS (
    SELECT COUNT(*) FILTER (WHERE n >= 2) AS recurrentes, COUNT(*) AS total
    FROM (SELECT f.sk_cliente, COUNT(DISTINCT f.id_venta) AS n FROM dw.fact_ventas f
          JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo WHERE dt.anio=p_anio AND f.sk_cliente<>-1
          GROUP BY f.sk_cliente) x),
  nu AS (
    SELECT COUNT(*) AS nuevos FROM (SELECT f.sk_cliente, MIN(dt.anio) AS a FROM dw.fact_ventas f
          JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo WHERE f.sk_cliente<>-1 GROUP BY f.sk_cliente) x
    WHERE a = p_anio),
  rp AS (
    SELECT 100.0*SUM(f.cantidad_recibida)/NULLIF(SUM(f.cantidad_esperada),0) AS cumpl,
           100.0*SUM(f.cantidad_danada)/NULLIF(SUM(f.cantidad_recibida),0) AS dan
    FROM dw.fact_recepcion_producto f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
    JOIN dw.dim_tipo_recepcion t ON t.sk_tipo_recepcion=f.sk_tipo_recepcion AND t.tipo_recepcion='Compra'
    WHERE dt.anio = p_anio),
  rl AS (
    SELECT COUNT(*) AS n, COALESCE(SUM(f.monto_reclamado_usd),0) AS monto,
           COUNT(*) FILTER (WHERE f.resuelto=0) AS abiertos
    FROM dw.fact_reclamo f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo WHERE dt.anio = p_anio),
  tr AS (
    SELECT SUM(f.costo_logistico_total_usd)/NULLIF(SUM(f.unidades_trasladadas),0) AS cpu
    FROM dw.fact_traslado f JOIN dw.dim_tiempo dt ON f.sk_tiempo_salida=dt.sk_tiempo WHERE dt.anio = p_anio),
  inv AS (
    SELECT SUM(f.unidades*COALESCE(f.costo_unitario_usd,0)) AS valor
    FROM dw.fact_inventario_item f JOIN dw.dim_estado_item e ON e.sk_estado_item=f.sk_estado_item
    WHERE e.nombre_estado IN ('Disponible','Reservado','En Tránsito','Bloqueado'))
  SELECT 1, 'Ventas (USD)', ROUND(v.ven,2), 'USD' FROM v UNION ALL
  SELECT 2, 'Utilidad (USD)', ROUND(v.uti,2), 'USD' FROM v UNION ALL
  SELECT 3, 'Margen sobre ventas', ROUND(100.0*v.uti/NULLIF(v.ven,0),2), '%' FROM v UNION ALL
  SELECT 4, 'Crecimiento vs año anterior', ROUND(100.0*(v.ven/NULLIF(vp.ven,0)-1),2), '%' FROM v, vp UNION ALL
  SELECT 5, 'Facturas', v.fac, 'n' FROM v UNION ALL
  SELECT 6, 'Unidades vendidas', v.uni, 'n' FROM v UNION ALL
  SELECT 7, 'Ticket promedio (USD)', ROUND(v.ven/NULLIF(v.fac,0),2), 'USD' FROM v UNION ALL
  SELECT 8, 'Clientes activos', v.cli, 'n' FROM v UNION ALL
  SELECT 9, 'Clientes nuevos', nu.nuevos, 'n' FROM nu UNION ALL
  SELECT 10, 'Tasa de recompra (clientes con 2+ facturas)', ROUND(100.0*rc.recurrentes/NULLIF(rc.total,0),2), '%' FROM rc UNION ALL
  SELECT 11, 'Descuentos como % de la venta bruta', ROUND(100.0*v.dto/NULLIF(v.ven+v.dto,0),2), '%' FROM v UNION ALL
  SELECT 12, 'Días promedio de compra a venta', ROUND(v.dias_venta,1), 'días' FROM v UNION ALL
  SELECT 13, 'Cumplimiento de proveedores', ROUND(rp.cumpl,2), '%' FROM rp UNION ALL
  SELECT 14, 'Unidades dañadas en recepción', ROUND(rp.dan,2), '%' FROM rp UNION ALL
  SELECT 15, 'Reclamos generados', rl.n, 'n' FROM rl UNION ALL
  SELECT 16, 'Reclamos abiertos', rl.abiertos, 'n' FROM rl UNION ALL
  SELECT 17, 'Monto reclamado (USD)', ROUND(rl.monto,2), 'USD' FROM rl UNION ALL
  SELECT 18, 'Costo logístico por unidad trasladada (USD)', ROUND(tr.cpu,2), 'USD' FROM tr UNION ALL
  SELECT 19, 'Valor del inventario actual (USD)', ROUND(inv.valor,2), 'USD' FROM inv
  ORDER BY 1;
$$;
-- ============================================================================
-- 3. REPORTES QUE CRUZAN ESTRELLAS
-- ============================================================================
-- 3.1 Clientes nuevos vs recurrentes y retención por semestre
CREATE OR REPLACE VIEW dw.vw_rpt_clientes_semestre AS
WITH pc AS (
  SELECT f.sk_cliente, dt.anio_semestre, dt.anio, dt.semestre, SUM(f.total_linea_usd) AS ventas
  FROM dw.fact_ventas f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
  WHERE f.sk_cliente <> -1 GROUP BY f.sk_cliente, dt.anio_semestre, dt.anio, dt.semestre),
pr AS (SELECT sk_cliente, MIN(anio_semestre) AS primer_semestre FROM pc GROUP BY sk_cliente),
ant AS (
  SELECT a.sk_cliente, a.anio_semestre,
         EXISTS (SELECT 1 FROM pc b WHERE b.sk_cliente=a.sk_cliente
                 AND b.anio*2+b.semestre = a.anio*2+a.semestre-1) AS compro_semestre_anterior
  FROM pc a)
SELECT pc.anio_semestre,
       COUNT(*) AS clientes_activos,
       COUNT(*) FILTER (WHERE pr.primer_semestre = pc.anio_semestre) AS nuevos,
       COUNT(*) FILTER (WHERE pr.primer_semestre < pc.anio_semestre) AS recurrentes,
       ROUND(100.0*COUNT(*) FILTER (WHERE pr.primer_semestre < pc.anio_semestre)/COUNT(*),2) AS pct_recurrentes,
       ROUND(SUM(pc.ventas) FILTER (WHERE pr.primer_semestre = pc.anio_semestre),2) AS ventas_nuevos_usd,
       ROUND(SUM(pc.ventas) FILTER (WHERE pr.primer_semestre < pc.anio_semestre),2) AS ventas_recurrentes_usd,
       COUNT(*) FILTER (WHERE ant.compro_semestre_anterior) AS retenidos_del_semestre_anterior
FROM pc JOIN pr ON pr.sk_cliente=pc.sk_cliente
JOIN ant ON ant.sk_cliente=pc.sk_cliente AND ant.anio_semestre=pc.anio_semestre
GROUP BY pc.anio_semestre ORDER BY pc.anio_semestre;
-- 3.2 Ciclo de capital: días desde que se compra la mercadería hasta que se vende (por categoría y proveedor)
CREATE OR REPLACE VIEW dw.vw_rpt_ciclo_compra_a_venta AS
SELECT dp.categoria, dv.nombre_proveedor AS proveedor, COUNT(*) AS unidades_vendidas,
       ROUND(AVG(f.dias_desde_compra),1) AS dias_prom,
       MIN(f.dias_desde_compra) AS dias_min, MAX(f.dias_desde_compra) AS dias_max,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY f.dias_desde_compra))::NUMERIC,1) AS dias_mediana
FROM dw.fact_ventas f
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
JOIN dw.dim_proveedor dv ON f.sk_proveedor=dv.sk_proveedor
WHERE f.dias_desde_compra IS NOT NULL
GROUP BY dp.categoria, dv.nombre_proveedor ORDER BY dias_prom DESC;
-- 3.3 Rentabilidad real por proveedor y semestre (Ventas + Compras): ¿quién deja más utilidad?
CREATE OR REPLACE VIEW dw.vw_rpt_rentabilidad_proveedor_semestre AS
SELECT dt.anio_semestre, dv.nombre_proveedor AS proveedor, SUM(f.cantidad) AS unidades_vendidas,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd, ROUND(SUM(COALESCE(f.costo_unitario_usd,0)),2) AS costo_usd,
       ROUND(SUM(COALESCE(f.utilidad_linea_usd,0)),2) AS utilidad_usd,
       ROUND(100.0*SUM(COALESCE(f.utilidad_linea_usd,0))/NULLIF(SUM(f.total_linea_usd),0),2) AS margen_pct
FROM dw.fact_ventas f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_proveedor dv ON f.sk_proveedor=dv.sk_proveedor
GROUP BY dt.anio_semestre, dv.nombre_proveedor ORDER BY dt.anio_semestre, utilidad_usd DESC;
-- 3.4 Canasta: pares de categorías que se compran juntas en una misma factura (soporte, confianza, lift)
CREATE OR REPLACE VIEW dw.vw_rpt_canasta_categorias AS
WITH vc AS (SELECT DISTINCT f.id_venta, dp.categoria FROM dw.fact_ventas f
            JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto WHERE f.sk_producto <> -1),
tot AS (SELECT COUNT(DISTINCT id_venta)::NUMERIC AS n FROM vc),
uni AS (SELECT categoria, COUNT(*)::NUMERIC AS n FROM vc GROUP BY categoria),
par AS (SELECT a.categoria AS a, b.categoria AS b, COUNT(*)::NUMERIC AS n
        FROM vc a JOIN vc b ON a.id_venta=b.id_venta AND a.categoria < b.categoria GROUP BY 1,2)
SELECT par.a AS categoria_a, par.b AS categoria_b, par.n::INT AS facturas_juntas,
       ROUND(100*par.n/tot.n,2) AS soporte_pct,
       ROUND(100*par.n/ua.n,2) AS confianza_a_a_b_pct,
       ROUND(100*par.n/ub.n,2) AS confianza_b_a_a_pct,
       ROUND((par.n/tot.n)/((ua.n/tot.n)*(ub.n/tot.n)),2) AS lift
FROM par, tot JOIN uni ua ON TRUE JOIN uni ub ON TRUE WHERE ua.categoria=par.a AND ub.categoria=par.b
ORDER BY lift DESC, facturas_juntas DESC;
-- ============================================================================
-- 4. CAPA DE MINERÍA DE DATOS (tablas de características listas para Python / Weka / Orange / Power BI)
-- ============================================================================
-- 4.1 Clientes -> clustering (k-means) o clasificación de abandono
CREATE OR REPLACE VIEW dw.vw_min_clientes AS
SELECT dc.id_cliente, dc.razon_social, COALESCE(dc.fidelidad,'Sin nivel') AS fidelidad,
       (CURRENT_DATE - MAX(dt.fecha)) AS recencia_dias,
       (MAX(dt.fecha) - MIN(dt.fecha)) AS antiguedad_dias,
       COUNT(DISTINCT f.id_venta) AS frecuencia,
       ROUND(SUM(f.total_linea_usd),2) AS monto_usd,
       ROUND(SUM(f.total_linea_usd)/COUNT(DISTINCT f.id_venta),2) AS ticket_prom_usd,
       SUM(f.cantidad) AS unidades,
       COUNT(DISTINCT f.sk_producto) AS productos_distintos,
       COUNT(DISTINCT dp.categoria) AS categorias_distintas,
       ROUND(100.0*COUNT(DISTINCT f.id_venta) FILTER (WHERE f.descuento_pct_cabecera > 0)
             / COUNT(DISTINCT f.id_venta),2) AS pct_facturas_con_descuento,
       ROUND(100.0*SUM(COALESCE(f.utilidad_linea_usd,0))/NULLIF(SUM(f.total_linea_usd),0),2) AS margen_aportado_pct,
       COUNT(DISTINCT f.sk_sede) AS sedes_distintas
FROM dw.fact_ventas f
JOIN dw.dim_cliente dc ON f.sk_cliente=dc.sk_cliente
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
WHERE f.sk_cliente <> -1
GROUP BY dc.id_cliente, dc.razon_social, dc.fidelidad;
-- 4.2 Canasta de compra -> reglas de asociación (Apriori / FP-Growth): una fila por factura y producto
CREATE OR REPLACE VIEW dw.vw_min_canasta AS
SELECT f.id_venta AS transaccion, dt.anio_semestre, ds.nombre_sede AS tienda,
       dp.categoria, dp.marca, dp.nombre_producto AS producto
FROM dw.fact_ventas f
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
WHERE f.sk_producto <> -1;
-- 4.3 Compras -> clasificación: ¿qué compras terminan con problemas? (variable objetivo: tuvo_reclamo)
CREATE OR REPLACE VIEW dw.vw_min_compras_riesgo AS
SELECT c.id_compra, dv.nombre_proveedor AS proveedor, COALESCE(da.nombre_agente,'Sin agente') AS agente,
       dm.codigo_iso AS moneda, c.anio_mes, c.unidades, c.compra_usd, c.volumen_m3,
       ROUND(c.flete_usd/NULLIF(c.compra_usd,0)*100,2) AS flete_pct, c.productos_distintos,
       r.dias_transito, r.esperadas, r.recibidas, r.danadas,
       ROUND(100.0*(r.esperadas-r.recibidas)/NULLIF(r.esperadas,0),2) AS pct_faltante,
       ROUND(100.0*r.danadas/NULLIF(r.recibidas,0),2) AS pct_danado,
       COALESCE(k.reclamos,0) AS reclamos,
       CASE WHEN COALESCE(k.reclamos,0) > 0 THEN 1 ELSE 0 END AS tuvo_reclamo
FROM (SELECT f.id_compra, MIN(f.sk_proveedor) AS sk_proveedor, MIN(f.sk_agente) AS sk_agente,
             MIN(f.sk_moneda) AS sk_moneda, MIN(dt.anio_mes) AS anio_mes,
             SUM(f.cantidad_unidades) AS unidades, SUM(f.total_usd) AS compra_usd,
             SUM(f.volumen_m3) AS volumen_m3, SUM(f.total_flete_usd) AS flete_usd,
             COUNT(DISTINCT f.sk_producto) AS productos_distintos
      FROM dw.fact_compra_detalle f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
      WHERE f.aprobado GROUP BY f.id_compra) c
JOIN dw.dim_proveedor dv ON dv.sk_proveedor=c.sk_proveedor
JOIN dw.dim_agente da ON da.sk_agente=c.sk_agente
JOIN dw.dim_moneda dm ON dm.sk_moneda=c.sk_moneda
JOIN (SELECT fr.id_compra, MIN(fr.dias_transito) AS dias_transito, SUM(fr.unidades_esperadas) AS esperadas,
             SUM(fr.unidades_recibidas) AS recibidas, SUM(fr.unidades_danadas) AS danadas
      FROM dw.fact_recepcion fr WHERE fr.id_compra IS NOT NULL GROUP BY fr.id_compra) r ON r.id_compra=c.id_compra
LEFT JOIN (SELECT r2.id_compra, COUNT(*) AS reclamos
           FROM dw.fact_reclamo k2 JOIN dw.fact_recepcion r2 ON r2.id_recepcion=k2.id_recepcion
           WHERE r2.id_compra IS NOT NULL GROUP BY r2.id_compra) k ON k.id_compra=c.id_compra;
-- 4.4 Serie mensual de ventas -> pronóstico (regresión, ARIMA, Prophet). Incluye variables de estacionalidad.
CREATE OR REPLACE VIEW dw.vw_min_serie_ventas_mensual AS
SELECT dt.anio_mes, dt.anio, dt.mes, dt.trimestre, dt.semestre,
       ds.nombre_sede AS tienda, dp.categoria,
       COUNT(DISTINCT f.id_venta) AS facturas, SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(COALESCE(f.utilidad_linea_usd,0)),2) AS utilidad_usd,
       ROUND(AVG(f.descuento_pct_cabecera)*100,2) AS descuento_prom_pct
FROM dw.fact_ventas f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
GROUP BY dt.anio_mes, dt.anio, dt.mes, dt.trimestre, dt.semestre, ds.nombre_sede, dp.categoria
ORDER BY dt.anio_mes, ds.nombre_sede, dp.categoria;
-- ============================================================================
-- 5. AUDITORÍA INTEGRAL DEL DW
--    Ejecuta todas las verificaciones, guarda el resultado con fecha y deja un semáforo (OK / ALERTA).
--    Uso:  CALL dw.p_auditoria_dw();   SELECT * FROM dw.vw_aud_resumen;
-- ============================================================================
CREATE TABLE IF NOT EXISTS dw.resultado_auditoria (
  id_resultado SERIAL PRIMARY KEY,
  id_ejecucion INT NOT NULL, fecha_ejecucion TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  codigo VARCHAR(6) NOT NULL, modulo VARCHAR(30) NOT NULL, descripcion TEXT NOT NULL,
  severidad VARCHAR(10) NOT NULL, afectados INT NOT NULL, estado VARCHAR(10) NOT NULL,
  vista_detalle VARCHAR(80)
);
CREATE OR REPLACE PROCEDURE dw.p_registrar_auditoria(
  p_ejec INT, p_codigo TEXT, p_modulo TEXT, p_desc TEXT, p_sev TEXT, p_sql TEXT, p_vista TEXT DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE v_n INT;
BEGIN
  EXECUTE 'SELECT COUNT(*) FROM (' || p_sql || ') q' INTO v_n;
  INSERT INTO dw.resultado_auditoria(id_ejecucion,codigo,modulo,descripcion,severidad,afectados,estado,vista_detalle)
  VALUES (p_ejec,p_codigo,p_modulo,p_desc,p_sev,v_n, CASE WHEN v_n=0 THEN 'OK' ELSE 'ALERTA' END, p_vista);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.resultado_auditoria(id_ejecucion,codigo,modulo,descripcion,severidad,afectados,estado,vista_detalle)
  VALUES (p_ejec,p_codigo,p_modulo,p_desc||' [ERROR: '||SQLERRM||']',p_sev,-1,'ERROR',p_vista);
END; $$;
CREATE OR REPLACE PROCEDURE dw.p_auditoria_dw()
LANGUAGE plpgsql AS $$
DECLARE e INT;
BEGIN
  SELECT COALESCE(MAX(id_ejecucion),0)+1 INTO e FROM dw.resultado_auditoria;
  -- ----- Conciliación OLTP vs DW (¿el ETL perdió o duplicó datos?) -----
  CALL dw.p_registrar_auditoria(e,'X01','Conciliación','Monto total de ventas: OLTP distinto de DW','ALTA',
    'SELECT 1 WHERE ROUND((SELECT COALESCE(SUM(monto_total_usd),0) FROM public.venta),2) <> ROUND((SELECT COALESCE(SUM(m),0) FROM (SELECT DISTINCT id_venta, monto_cabecera_usd AS m FROM dw.fact_ventas) z),2)');
  CALL dw.p_registrar_auditoria(e,'X02','Conciliación','Cantidad de ítems vendidos: OLTP distinto de fact_ventas','ALTA',
    'SELECT 1 WHERE (SELECT COUNT(*) FROM public.detalle_venta) <> (SELECT COUNT(*) FROM dw.fact_ventas)');
  CALL dw.p_registrar_auditoria(e,'X03','Conciliación','Líneas de compra: OLTP distinto de fact_compra_detalle','ALTA',
    'SELECT 1 WHERE (SELECT COUNT(*) FROM public.detalle_compra) <> (SELECT COUNT(*) FROM dw.fact_compra_detalle)');
  CALL dw.p_registrar_auditoria(e,'X04','Conciliación','Ítems físicos: OLTP distinto de fact_inventario_item','ALTA',
    'SELECT 1 WHERE (SELECT COUNT(*) FROM public.item) <> (SELECT COUNT(*) FROM dw.fact_inventario_item)');
  CALL dw.p_registrar_auditoria(e,'X05','Conciliación','Reclamos: OLTP distinto de fact_reclamo','ALTA',
    'SELECT 1 WHERE (SELECT COUNT(*) FROM public.reclamo) <> (SELECT COUNT(*) FROM dw.fact_reclamo)');
  CALL dw.p_registrar_auditoria(e,'X06','Conciliación','Detalle de recepción: OLTP distinto de fact_recepcion_producto','ALTA',
    'SELECT 1 WHERE (SELECT COUNT(*) FROM public.detalle_recepcion) <> (SELECT COUNT(*) FROM dw.fact_recepcion_producto)');
  CALL dw.p_registrar_auditoria(e,'X07','Conciliación','Costo de productos trasladados: OLTP distinto de fact_costo_producto','ALTA',
    'SELECT 1 WHERE (SELECT COUNT(*) FROM public.costo_producto) <> (SELECT COUNT(*) FROM dw.fact_costo_producto)');
  CALL dw.p_registrar_auditoria(e,'X08','Conciliación','Reservas: OLTP distinto de fact_reserva','MEDIA',
    'SELECT 1 WHERE (SELECT COUNT(*) FROM public.reserva) <> (SELECT COUNT(*) FROM dw.fact_reserva)');
  CALL dw.p_registrar_auditoria(e,'X09','Integridad','Hechos con llaves "Desconocido" (sk = -1) en dimensiones clave','MEDIA',
    'SELECT sk_fact_venta FROM dw.fact_ventas WHERE sk_producto=-1 OR sk_cliente=-1 OR sk_sede=-1 OR sk_vendedor=-1 OR sk_tiempo=-1 OR sk_proveedor=-1 UNION ALL SELECT sk_fact_reclamo FROM dw.fact_reclamo WHERE sk_producto=-1 OR sk_proveedor=-1 OR sk_sede=-1');
  CALL dw.p_registrar_auditoria(e,'X10','Integridad','Errores de calidad registrados durante el ETL','MEDIA',
    'SELECT 1 FROM dw.errores_calidad');
  CALL dw.p_registrar_auditoria(e,'X11','Integridad','Frescura: último ETL del núcleo con más de 24 horas','BAJA',
    'SELECT 1 WHERE COALESCE((SELECT MAX(fecha) FROM dw.log_etl WHERE paso=''Núcleo'' AND estado=''OK''),''1900-01-01'') < CURRENT_TIMESTAMP - INTERVAL ''24 hours''');
  -- ----- Ventas -----
  CALL dw.p_registrar_auditoria(e,'V01','Ventas','Facturas cuya cabecera no cuadra con la suma de sus líneas','ALTA',
    'SELECT * FROM dw.vw_aud_ventas_cuadre WHERE estado <> ''OK''','dw.vw_aud_ventas_cuadre');
  CALL dw.p_registrar_auditoria(e,'V02','Ventas','Ítems vendidos con costo estimado o sin costo','MEDIA',
    'SELECT * FROM dw.vw_aud_ventas_sin_costo','dw.vw_aud_ventas_sin_costo');
  CALL dw.p_registrar_auditoria(e,'V03','Ventas','Ventas con fecha fuera del calendario','ALTA',
    'SELECT * FROM dw.vw_aud_ventas_fecha_invalida','dw.vw_aud_ventas_fecha_invalida');
  CALL dw.p_registrar_auditoria(e,'V04','Ventas','Descuento unitario mayor o igual al precio','ALTA',
    'SELECT * FROM dw.vw_aud_ventas_descuento_invalido','dw.vw_aud_ventas_descuento_invalido');
  CALL dw.p_registrar_auditoria(e,'V05','Ventas','Ventas por debajo del costo (pérdida)','ALTA',
    'SELECT * FROM dw.vw_aud_ventas_bajo_costo','dw.vw_aud_ventas_bajo_costo');
  CALL dw.p_registrar_auditoria(e,'V06','Ventas','Vendedores registrando ventas en otra sede','MEDIA',
    'SELECT * FROM dw.vw_aud_ventas_vendedor_otra_sede','dw.vw_aud_ventas_vendedor_otra_sede');
  CALL dw.p_registrar_auditoria(e,'V07','Ventas','Meses sin tipo de cambio BOB para convertir','BAJA',
    'SELECT * FROM dw.vw_aud_ventas_sin_tasa_bob','dw.vw_aud_ventas_sin_tasa_bob');
  -- ----- Compras, costos y precios -----
  CALL dw.p_registrar_auditoria(e,'C01','Compras','Compras cuya cabecera no cuadra con sus líneas','ALTA',
    'SELECT * FROM dw.vw_aud_compras_cuadre WHERE estado <> ''OK''','dw.vw_aud_compras_cuadre');
  CALL dw.p_registrar_auditoria(e,'C02','Compras','Compras estancadas (pendientes o sin llegar)','MEDIA',
    'SELECT * FROM dw.vw_aud_compras_estancadas','dw.vw_aud_compras_estancadas');
  CALL dw.p_registrar_auditoria(e,'K01','Costos','Costo logístico del encabezado distinto al detalle por producto','ALTA',
    'SELECT * FROM dw.vw_aud_costo_conciliacion WHERE estado <> ''OK''','dw.vw_aud_costo_conciliacion');
  CALL dw.p_registrar_auditoria(e,'K02','Precios','Precio de venta menor al costo landed','ALTA',
    'SELECT * FROM dw.vw_aud_precio_bajo_costo','dw.vw_aud_precio_bajo_costo');
  CALL dw.p_registrar_auditoria(e,'K03','Precios','Productos en sede sin precio de venta fijado','MEDIA',
    'SELECT * FROM dw.vw_aud_precio_sin_fijar','dw.vw_aud_precio_sin_fijar');
  CALL dw.p_registrar_auditoria(e,'K04','Precios','Precio fijado por debajo del recomendado','BAJA',
    'SELECT * FROM dw.vw_aud_precio_bajo_recomendado','dw.vw_aud_precio_bajo_recomendado');
  CALL dw.p_registrar_auditoria(e,'K05','Traslados','Traslados incompletos, en tránsito o sin costo logístico','MEDIA',
    'SELECT * FROM dw.vw_aud_traslados','dw.vw_aud_traslados');
  -- ----- Inventario y reservas -----
  CALL dw.p_registrar_auditoria(e,'I01','Inventario','Ítems bloqueados hace más de 30 días','MEDIA',
    'SELECT * FROM dw.vw_aud_inventario_bloqueados','dw.vw_aud_inventario_bloqueados');
  CALL dw.p_registrar_auditoria(e,'I02','Inventario','Estado del ítem inconsistente con su venta','ALTA',
    'SELECT * FROM dw.vw_aud_inventario_vendido_inconsistente','dw.vw_aud_inventario_vendido_inconsistente');
  CALL dw.p_registrar_auditoria(e,'I03','Inventario','Stock acumulado negativo en el kardex','ALTA',
    'SELECT * FROM dw.vw_aud_inventario_stock_negativo','dw.vw_aud_inventario_stock_negativo');
  CALL dw.p_registrar_auditoria(e,'I04','Inventario','Productos por debajo del stock mínimo (reabastecer)','MEDIA',
    'SELECT * FROM dw.vw_rpt_stock_actual WHERE alerta = ''REABASTECER''','dw.vw_rpt_stock_actual');
  CALL dw.p_registrar_auditoria(e,'R01','Reservas','Reservas activas con vencimiento pasado','MEDIA',
    'SELECT * FROM dw.vw_aud_reservas_activas_vencidas','dw.vw_aud_reservas_activas_vencidas');
  -- ----- Recepciones y reclamos -----
  CALL dw.p_registrar_auditoria(e,'Q01','Reclamos','Reclamos sin historial','ALTA',
    'SELECT * FROM dw.vw_aud_reclamos_sin_historial','dw.vw_aud_reclamos_sin_historial');
  CALL dw.p_registrar_auditoria(e,'Q02','Reclamos','Transiciones de estado no permitidas','ALTA',
    'SELECT * FROM dw.vw_aud_reclamos_transiciones_invalidas','dw.vw_aud_reclamos_transiciones_invalidas');
  CALL dw.p_registrar_auditoria(e,'Q03','Reclamos','Reclamos abiertos sin monto (detalle sin completar)','MEDIA',
    'SELECT * FROM dw.vw_aud_reclamos_sin_monto','dw.vw_aud_reclamos_sin_monto');
  CALL dw.p_registrar_auditoria(e,'Q04','Reclamos','Reclamos abiertos hace más de 30 días','MEDIA',
    'SELECT * FROM dw.vw_aud_reclamos_vencidos','dw.vw_aud_reclamos_vencidos');
  CALL dw.p_registrar_auditoria(e,'Q05','Reclamos','Unidades reclamadas distintas a faltante + dañado','MEDIA',
    'SELECT * FROM dw.vw_aud_reclamos_vs_recepcion','dw.vw_aud_reclamos_vs_recepcion');
  CALL dw.p_registrar_auditoria(e,'Q06','Recepciones','Recepciones huérfanas (sin compra ni traslado)','ALTA',
    'SELECT * FROM dw.vw_aud_recepciones_huerfanas','dw.vw_aud_recepciones_huerfanas');
  CALL dw.p_registrar_auditoria(e,'Q07','Recepciones','Recepciones con fecha fuera del calendario','ALTA',
    'SELECT * FROM dw.vw_aud_recepciones_fecha_invalida','dw.vw_aud_recepciones_fecha_invalida');
  CALL dw.p_registrar_auditoria(e,'Q08','Recepciones','Estado de recepción incongruente con lo contado','MEDIA',
    'SELECT * FROM dw.vw_aud_recepciones_estado_incongruente','dw.vw_aud_recepciones_estado_incongruente');
  CALL dw.p_registrar_auditoria(e,'Q09','Recepciones','Productos recibidos por encima de lo esperado','BAJA',
    'SELECT * FROM dw.vw_aud_recepciones_exceso','dw.vw_aud_recepciones_exceso');
  CALL dw.p_registrar_auditoria(e,'Q10','Recepciones','Recepciones hechas por usuarios de otra sede','BAJA',
    'SELECT * FROM dw.vw_rpt_recepciones_usuario_otra_sede','dw.vw_rpt_recepciones_usuario_otra_sede');
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  SELECT 'Auditoría DW', CASE WHEN COUNT(*) FILTER (WHERE estado='ERROR')>0 THEN 'ERROR' ELSE 'OK' END,
         'Ejecución '||e||': '||COUNT(*) FILTER (WHERE estado='ALERTA')||' alertas, '||
         COUNT(*) FILTER (WHERE estado='OK')||' verificaciones OK', COUNT(*)::INT
  FROM dw.resultado_auditoria WHERE id_ejecucion=e;
END; $$;
-- Semáforo de la última auditoría (ordenado por severidad)
CREATE OR REPLACE VIEW dw.vw_aud_resumen AS
SELECT codigo, modulo, descripcion, severidad, afectados, estado, vista_detalle, fecha_ejecucion
FROM dw.resultado_auditoria
WHERE id_ejecucion = (SELECT MAX(id_ejecucion) FROM dw.resultado_auditoria)
ORDER BY CASE estado WHEN 'ERROR' THEN 0 WHEN 'ALERTA' THEN 1 ELSE 2 END,
         CASE severidad WHEN 'ALTA' THEN 1 WHEN 'MEDIA' THEN 2 ELSE 3 END, codigo;
-- ============================================================================
-- 6. ORQUESTADOR GENERAL
--    Uso:  CALL dw.etl_todo();      (carga el núcleo una sola vez, luego cada estrella, luego audita)
--    Si una estrella falla, las demás continúan y el error queda en dw.log_etl.
-- ============================================================================
CREATE OR REPLACE PROCEDURE dw.etl_todo()
LANGUAGE plpgsql AS $$
DECLARE v_inicio TIMESTAMP := CLOCK_TIMESTAMP(); v_fallos INT := 0;
BEGIN
  CALL dw.etl_cargar_nucleo();
  BEGIN CALL dw.etl_ventas_todo(FALSE);
  EXCEPTION WHEN OTHERS THEN v_fallos := v_fallos + 1; RAISE WARNING 'Falló Ventas: %', SQLERRM; END;
  BEGIN CALL dw.etl_compras_costos_todo(FALSE);
  EXCEPTION WHEN OTHERS THEN v_fallos := v_fallos + 1; RAISE WARNING 'Falló Compras/Costos/Inventario/Reservas: %', SQLERRM; END;
  BEGIN CALL dw.etl_recepcion_reclamos_todo(FALSE);
  EXCEPTION WHEN OTHERS THEN v_fallos := v_fallos + 1; RAISE WARNING 'Falló Recepciones/Reclamos: %', SQLERRM; END;
  CALL dw.p_auditoria_dw();
  INSERT INTO dw.log_etl(paso,estado,mensaje)
  VALUES ('ETL Total', CASE WHEN v_fallos=0 THEN 'OK' ELSE 'PARCIAL' END,
          'Pipeline completo en '||ROUND(EXTRACT(EPOCH FROM (CLOCK_TIMESTAMP()-v_inicio))::NUMERIC,2)::TEXT||
          ' s; módulos con error: '||v_fallos);
END; $$;
