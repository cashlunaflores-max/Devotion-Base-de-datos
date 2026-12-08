-- ============================================================================
-- DATA WAREHOUSE v2 - ESTRELLA 5 (RECEPCIONES) Y ESTRELLA 7 (RECLAMOS)
--   Estrella 5: fact_recepcion          (grano: 1 fila = 1 recepción, de compra o de traslado)
--               fact_recepcion_producto (grano: 1 fila = 1 producto de 1 recepción = detalle_recepcion)
--   Estrella 7: fact_reclamo            (grano: 1 fila = 1 reclamo)
-- Cambios v2 respecto a la v1:
--   * Usa detalle_recepcion (esperada / recibida / dañada) -> mide cumplimiento y daño reales.
--   * Reclamos y recepciones se conectan con proveedor y agente logístico (dimensiones conformadas).
--   * Los reclamos SIN historial ya no se pierden: entran al hecho con tiene_historial = FALSE.
--   * Dimensiones por UPSERT (las llaves sustitutas no cambian entre cargas).
--   * La tasa de reclamo se mide contra unidades RECIBIDAS (antes contra unidades vendidas).
-- Requiere: script A (núcleo + dimensiones conformadas) ya ejecutado.
-- ============================================================================
-- ============================================================================
-- 1. DIMENSIONES PROPIAS (junk)
-- ============================================================================
CREATE TABLE IF NOT EXISTS dw.dim_tipo_recepcion (
  sk_tipo_recepcion SERIAL PRIMARY KEY, tipo_recepcion VARCHAR(20) UNIQUE NOT NULL);
CREATE TABLE IF NOT EXISTS dw.dim_estado_recepcion (
  sk_estado_recepcion SERIAL PRIMARY KEY, estado_recepcion VARCHAR(20) UNIQUE NOT NULL);
CREATE TABLE IF NOT EXISTS dw.dim_estado_reclamo (
  sk_estado_reclamo SERIAL PRIMARY KEY, estado_reclamo VARCHAR(20) UNIQUE NOT NULL);
CREATE TABLE IF NOT EXISTS dw.dim_entidad_reclamada (
  sk_entidad SERIAL PRIMARY KEY, entidad VARCHAR(50) UNIQUE NOT NULL);
CREATE TABLE IF NOT EXISTS dw.dim_tipo_fallo (
  sk_tipo_fallo SERIAL PRIMARY KEY, tipo_fallo VARCHAR(30) UNIQUE NOT NULL);
INSERT INTO dw.dim_tipo_recepcion(sk_tipo_recepcion,tipo_recepcion) VALUES (-1,'Desconocido') ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_estado_recepcion(sk_estado_recepcion,estado_recepcion) VALUES (-1,'Desconocido') ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_estado_reclamo(sk_estado_reclamo,estado_reclamo) VALUES (-1,'Desconocido') ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_entidad_reclamada(sk_entidad,entidad) VALUES (-1,'Desconocida') ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_tipo_fallo(sk_tipo_fallo,tipo_fallo) VALUES (-1,'Desconocido') ON CONFLICT DO NOTHING;
-- ============================================================================
-- 2. CAPA PLATA
-- ============================================================================
CREATE TABLE IF NOT EXISTS dw.plata_recepcion (
  id_recepcion INT PRIMARY KEY, id_sede INT NOT NULL, id_usuario INT NOT NULL,
  fecha_recepcion DATE NOT NULL, estado_recepcion VARCHAR(20) NOT NULL,
  tipo_recepcion VARCHAR(20) NOT NULL, id_compra INT, id_movimiento INT,
  id_proveedor INT, id_agente INT, fecha_origen DATE, dias_transito INT,
  unidades_esperadas INT, unidades_recibidas INT, unidades_danadas INT,
  reclamos INT, monto_reclamado_usd DECIMAL(12,2)
);
CREATE TABLE IF NOT EXISTS dw.plata_recepcion_producto (
  id_detalle_recepcion INT PRIMARY KEY, id_recepcion INT NOT NULL, id_producto INT NOT NULL,
  id_sede INT, id_usuario INT, id_proveedor INT, id_agente INT, fecha_recepcion DATE,
  tipo_recepcion VARCHAR(20), estado_recepcion VARCHAR(20),
  cantidad_esperada INT, cantidad_recibida INT, cantidad_danada INT,
  cantidad_faltante INT, cantidad_exceso INT, tiene_observacion BOOLEAN
);
CREATE TABLE IF NOT EXISTS dw.plata_reclamo (
  id_reclamo INT PRIMARY KEY, id_recepcion INT NOT NULL, id_sede INT, id_usuario INT NOT NULL,
  id_producto INT NOT NULL, id_proveedor INT,
  tipo_fallo VARCHAR(30), entidad_reclamada VARCHAR(50), cantidad INT, monto_reclamado_usd DECIMAL(9,2),
  estado_actual VARCHAR(20) NOT NULL, fecha_reclamo DATE NOT NULL,
  estado_final VARCHAR(20), fecha_resolucion DATE, dias_resolucion INT, dias_abierto INT,
  num_transiciones INT, tiene_historial BOOLEAN NOT NULL DEFAULT FALSE
);
-- ============================================================================
-- 3. CAPA ORO: HECHOS
-- ============================================================================
CREATE TABLE IF NOT EXISTS dw.fact_recepcion (
  sk_fact_recepcion BIGSERIAL PRIMARY KEY,
  sk_tiempo INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_sede INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_usuario INT NOT NULL REFERENCES dw.dim_usuario(sk_usuario),
  sk_proveedor INT NOT NULL REFERENCES dw.dim_proveedor(sk_proveedor),
  sk_agente INT NOT NULL REFERENCES dw.dim_agente(sk_agente),
  sk_tipo_recepcion INT NOT NULL REFERENCES dw.dim_tipo_recepcion(sk_tipo_recepcion),
  sk_estado_recepcion INT NOT NULL REFERENCES dw.dim_estado_recepcion(sk_estado_recepcion),
  id_recepcion INT UNIQUE NOT NULL, id_compra INT, id_movimiento INT,
  dias_transito INT, unidades_esperadas INT, unidades_recibidas INT, unidades_danadas INT,
  reclamos INT, monto_reclamado_usd DECIMAL(12,2)
);
CREATE INDEX IF NOT EXISTS ix_fact_recepcion_tiempo ON dw.fact_recepcion(sk_tiempo);
CREATE INDEX IF NOT EXISTS ix_fact_recepcion_sede ON dw.fact_recepcion(sk_sede);
CREATE TABLE IF NOT EXISTS dw.fact_recepcion_producto (
  sk_fact_recepcion_prod BIGSERIAL PRIMARY KEY,
  sk_tiempo INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_sede INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_usuario INT NOT NULL REFERENCES dw.dim_usuario(sk_usuario),
  sk_producto INT NOT NULL REFERENCES dw.dim_producto(sk_producto),
  sk_proveedor INT NOT NULL REFERENCES dw.dim_proveedor(sk_proveedor),
  sk_agente INT NOT NULL REFERENCES dw.dim_agente(sk_agente),
  sk_tipo_recepcion INT NOT NULL REFERENCES dw.dim_tipo_recepcion(sk_tipo_recepcion),
  sk_estado_recepcion INT NOT NULL REFERENCES dw.dim_estado_recepcion(sk_estado_recepcion),
  id_detalle_recepcion INT UNIQUE NOT NULL, id_recepcion INT NOT NULL,
  cantidad_esperada INT, cantidad_recibida INT, cantidad_danada INT,
  cantidad_faltante INT, cantidad_exceso INT, tiene_observacion BOOLEAN
);
CREATE INDEX IF NOT EXISTS ix_fact_recprod_producto ON dw.fact_recepcion_producto(sk_producto);
CREATE INDEX IF NOT EXISTS ix_fact_recprod_proveedor ON dw.fact_recepcion_producto(sk_proveedor);
CREATE TABLE IF NOT EXISTS dw.fact_reclamo (
  sk_fact_reclamo BIGSERIAL PRIMARY KEY,
  sk_tiempo INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_tiempo_resolucion INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_producto INT NOT NULL REFERENCES dw.dim_producto(sk_producto),
  sk_sede INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_usuario_registra INT NOT NULL REFERENCES dw.dim_usuario(sk_usuario),
  sk_proveedor INT NOT NULL REFERENCES dw.dim_proveedor(sk_proveedor),
  sk_estado_reclamo INT NOT NULL REFERENCES dw.dim_estado_reclamo(sk_estado_reclamo),
  sk_entidad_reclamada INT NOT NULL REFERENCES dw.dim_entidad_reclamada(sk_entidad),
  sk_tipo_fallo INT NOT NULL REFERENCES dw.dim_tipo_fallo(sk_tipo_fallo),
  id_reclamo INT UNIQUE NOT NULL, id_recepcion INT NOT NULL,
  cantidad INT, monto_reclamado_usd DECIMAL(9,2),
  dias_resolucion INT, dias_abierto INT, num_transiciones INT,
  resuelto INT NOT NULL DEFAULT 0,       -- 1 = estado terminal (Completado / No Resuelto / Abortado)
  tiene_historial BOOLEAN NOT NULL DEFAULT TRUE
);
CREATE INDEX IF NOT EXISTS ix_fact_reclamo_tiempo ON dw.fact_reclamo(sk_tiempo);
CREATE INDEX IF NOT EXISTS ix_fact_reclamo_producto ON dw.fact_reclamo(sk_producto);
CREATE INDEX IF NOT EXISTS ix_fact_reclamo_proveedor ON dw.fact_reclamo(sk_proveedor);
-- ============================================================================
-- 4. ETL
-- ============================================================================
CREATE OR REPLACE PROCEDURE dw.etl_cargar_bronce_recepcion_reclamos()
LANGUAGE plpgsql AS $$
DECLARE v_registros INT := 0;
BEGIN
  -- recepcion*, detalle_recepcion, compra y movimiento ya están en el núcleo
  CALL dw.p_copiar_bronce(ARRAY['reclamo','historial_reclamo']);
  SELECT COUNT(*) INTO v_registros FROM dw.bronce_reclamo;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Bronce Recepciones/Reclamos','OK','Copia cruda completada',v_registros);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Bronce Recepciones/Reclamos','ERROR',SQLERRM);
  RAISE;
END; $$;
CREATE OR REPLACE PROCEDURE dw.etl_cargar_plata_recepcion_reclamos()
LANGUAGE plpgsql AS $$
DECLARE v_registros INT := 0;
BEGIN
  TRUNCATE dw.plata_recepcion, dw.plata_recepcion_producto, dw.plata_reclamo;
  DELETE FROM dw.errores_calidad WHERE modulo IN ('recepciones','reclamos');
  -- ---------- Recepciones de compra ----------
  INSERT INTO dw.plata_recepcion (
    id_recepcion,id_sede,id_usuario,fecha_recepcion,estado_recepcion,tipo_recepcion,id_compra,id_movimiento,
    id_proveedor,id_agente,fecha_origen,dias_transito,unidades_esperadas,unidades_recibidas,unidades_danadas,
    reclamos,monto_reclamado_usd)
  SELECT r.id_recepcion, r.id_sede, r.id_usuario, r.fecha_recepcion, INITCAP(TRIM(r.estado_recepcion)),
         'Compra', rc.id_compra, NULL, c.id_proveedor, c.id_agente, c.fecha_compra,
         (r.fecha_recepcion - c.fecha_compra),
         COALESCE(d.esperadas, (SELECT SUM(dc.cantidad_unidades) FROM dw.bronce_detalle_compra dc WHERE dc.id_compra=rc.id_compra), 0),
         COALESCE(d.recibidas,0), COALESCE(d.danadas,0), COALESCE(k.reclamos,0), COALESCE(k.monto,0)
  FROM dw.bronce_recepcion r
  JOIN dw.bronce_recepcion_compra rc ON r.id_recepcion = rc.id_recepcion
  JOIN dw.bronce_compra c ON rc.id_compra = c.id_compra
  LEFT JOIN (SELECT id_recepcion, SUM(cantidad_esperada) esperadas, SUM(cantidad_recibida) recibidas,
                    SUM(cantidad_danada) danadas FROM dw.bronce_detalle_recepcion GROUP BY 1) d ON d.id_recepcion=r.id_recepcion
  LEFT JOIN (SELECT id_recepcion, COUNT(*) reclamos, SUM(monto_reclamado_usd) monto
             FROM dw.bronce_reclamo GROUP BY 1) k ON k.id_recepcion=r.id_recepcion;
  -- ---------- Recepciones de traslado (almacén -> tienda) ----------
  INSERT INTO dw.plata_recepcion (
    id_recepcion,id_sede,id_usuario,fecha_recepcion,estado_recepcion,tipo_recepcion,id_compra,id_movimiento,
    id_proveedor,id_agente,fecha_origen,dias_transito,unidades_esperadas,unidades_recibidas,unidades_danadas,
    reclamos,monto_reclamado_usd)
  SELECT r.id_recepcion, r.id_sede, r.id_usuario, r.fecha_recepcion, INITCAP(TRIM(r.estado_recepcion)),
         'Movimiento', NULL, rm.id_movimiento, NULL, NULL, m.fecha_hora::DATE,
         (r.fecha_recepcion - m.fecha_hora::DATE),
         COALESCE(d.esperadas, (SELECT COUNT(*) FROM dw.bronce_detalle_movimiento dm WHERE dm.id_movimiento=rm.id_movimiento), 0),
         COALESCE(d.recibidas,0), COALESCE(d.danadas,0), COALESCE(k.reclamos,0), COALESCE(k.monto,0)
  FROM dw.bronce_recepcion r
  JOIN dw.bronce_recepcion_movimiento rm ON r.id_recepcion = rm.id_recepcion
  JOIN dw.bronce_movimiento m ON rm.id_movimiento = m.id_movimiento
  LEFT JOIN (SELECT id_recepcion, SUM(cantidad_esperada) esperadas, SUM(cantidad_recibida) recibidas,
                    SUM(cantidad_danada) danadas FROM dw.bronce_detalle_recepcion GROUP BY 1) d ON d.id_recepcion=r.id_recepcion
  LEFT JOIN (SELECT id_recepcion, COUNT(*) reclamos, SUM(monto_reclamado_usd) monto
             FROM dw.bronce_reclamo GROUP BY 1) k ON k.id_recepcion=r.id_recepcion;
  -- Huérfanas: se registran (no entran al hecho porque no se sabe de dónde vienen)
  INSERT INTO dw.errores_calidad(modulo,tabla_origen,id_registro,regla_incumplida,detalle)
  SELECT 'recepciones','bronce_recepcion', r.id_recepcion::TEXT, 'Recepción Huérfana',
         'Sin fila en recepcion_compra ni recepcion_movimiento'
  FROM dw.bronce_recepcion r
  WHERE NOT EXISTS (SELECT 1 FROM dw.bronce_recepcion_compra rc WHERE rc.id_recepcion=r.id_recepcion)
    AND NOT EXISTS (SELECT 1 FROM dw.bronce_recepcion_movimiento rm WHERE rm.id_recepcion=r.id_recepcion);
  -- ---------- Detalle de recepción (nueva tabla en v6) ----------
  INSERT INTO dw.plata_recepcion_producto
  SELECT d.id_detalle_recepcion, d.id_recepcion, d.id_producto, pr.id_sede, pr.id_usuario, pr.id_proveedor,
         pr.id_agente, pr.fecha_recepcion, pr.tipo_recepcion, pr.estado_recepcion,
         d.cantidad_esperada, d.cantidad_recibida, d.cantidad_danada,
         GREATEST(d.cantidad_esperada - d.cantidad_recibida, 0),
         GREATEST(d.cantidad_recibida - d.cantidad_esperada, 0),
         (NULLIF(TRIM(d.observacion),'') IS NOT NULL)
  FROM dw.bronce_detalle_recepcion d
  JOIN dw.plata_recepcion pr ON pr.id_recepcion = d.id_recepcion;
  INSERT INTO dw.errores_calidad(modulo,tabla_origen,id_registro,regla_incumplida,detalle)
  SELECT 'recepciones','plata_recepcion', pr.id_recepcion::TEXT, 'Recepción sin detalle',
         'La recepción no tiene filas en detalle_recepcion (sin conteo por producto)'
  FROM dw.plata_recepcion pr
  WHERE NOT EXISTS (SELECT 1 FROM dw.bronce_detalle_recepcion d WHERE d.id_recepcion=pr.id_recepcion);
  -- ---------- Reclamos ----------
  -- Se conservan TODOS los reclamos; el historial aporta estado final, fecha de resolución y nº de transiciones.
  INSERT INTO dw.errores_calidad(modulo,tabla_origen,id_registro,regla_incumplida,detalle)
  SELECT 'reclamos','bronce_reclamo', r.id_reclamo::TEXT, 'Sin Historial', 'Reclamo sin filas en historial_reclamo'
  FROM dw.bronce_reclamo r
  WHERE NOT EXISTS (SELECT 1 FROM dw.bronce_historial_reclamo h WHERE h.id_reclamo=r.id_reclamo);
  INSERT INTO dw.plata_reclamo
  SELECT r.id_reclamo, r.id_recepcion, rec.id_sede, r.id_usuario, r.id_producto, prv.id_proveedor,
         TRIM(r.tipo_fallo), TRIM(r.entidad_reclamada), r.cantidad, r.monto_reclamado_usd,
         TRIM(r.estado_reclamo), r.fecha_reclamo,
         h.estado_final, h.fecha_resolucion,
         CASE WHEN h.fecha_resolucion IS NOT NULL THEN (h.fecha_resolucion - r.fecha_reclamo) END,
         CASE WHEN h.fecha_resolucion IS NULL THEN (CURRENT_DATE - r.fecha_reclamo) END,
         COALESCE(h.transiciones,0), (h.transiciones IS NOT NULL AND h.transiciones > 0)
  FROM dw.bronce_reclamo r
  LEFT JOIN dw.bronce_recepcion rec ON rec.id_recepcion = r.id_recepcion
  LEFT JOIN dw.plata_proveedor prv ON LOWER(TRIM(prv.nombre_proveedor)) = LOWER(TRIM(r.entidad_reclamada))
  LEFT JOIN LATERAL (
      SELECT COUNT(*) AS transiciones,
             (ARRAY_AGG(hh.estado_nuevo ORDER BY hh.fecha_hora)
                 FILTER (WHERE hh.estado_nuevo IN ('Completado','Abortado','No Resuelto')))[1] AS estado_final,
             (MIN(hh.fecha_hora) FILTER (WHERE hh.estado_nuevo IN ('Completado','Abortado','No Resuelto')))::DATE AS fecha_resolucion
      FROM dw.bronce_historial_reclamo hh WHERE hh.id_reclamo = r.id_reclamo) h ON TRUE;
  SELECT COUNT(*) INTO v_registros FROM dw.plata_reclamo;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Plata Recepciones/Reclamos','OK','Limpieza completada (filas = reclamos)',v_registros);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Plata Recepciones/Reclamos','ERROR',SQLERRM);
  RAISE;
END; $$;
CREATE OR REPLACE PROCEDURE dw.etl_cargar_dims_recepcion_reclamos()
LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO dw.dim_tipo_recepcion(tipo_recepcion)
  SELECT DISTINCT tipo_recepcion FROM dw.plata_recepcion ON CONFLICT (tipo_recepcion) DO NOTHING;
  INSERT INTO dw.dim_estado_recepcion(estado_recepcion)
  SELECT DISTINCT estado_recepcion FROM dw.plata_recepcion ON CONFLICT (estado_recepcion) DO NOTHING;
  INSERT INTO dw.dim_estado_reclamo(estado_reclamo)
  SELECT estado_actual FROM dw.plata_reclamo
  UNION SELECT estado_final FROM dw.plata_reclamo WHERE estado_final IS NOT NULL
  ON CONFLICT (estado_reclamo) DO NOTHING;
  INSERT INTO dw.dim_entidad_reclamada(entidad)
  SELECT DISTINCT entidad_reclamada FROM dw.plata_reclamo
  WHERE entidad_reclamada IS NOT NULL AND entidad_reclamada <> '' ON CONFLICT (entidad) DO NOTHING;
  INSERT INTO dw.dim_tipo_fallo(tipo_fallo)
  SELECT DISTINCT tipo_fallo FROM dw.plata_reclamo
  WHERE tipo_fallo IS NOT NULL AND tipo_fallo <> '' ON CONFLICT (tipo_fallo) DO NOTHING;
END; $$;
CREATE OR REPLACE PROCEDURE dw.etl_cargar_hechos_recepcion_reclamos()
LANGUAGE plpgsql AS $$
DECLARE v_registros INT := 0;
BEGIN
  TRUNCATE dw.fact_recepcion, dw.fact_recepcion_producto, dw.fact_reclamo RESTART IDENTITY;
  INSERT INTO dw.fact_recepcion (
    sk_tiempo,sk_sede,sk_usuario,sk_proveedor,sk_agente,sk_tipo_recepcion,sk_estado_recepcion,
    id_recepcion,id_compra,id_movimiento,dias_transito,unidades_esperadas,unidades_recibidas,
    unidades_danadas,reclamos,monto_reclamado_usd)
  SELECT COALESCE(dt.sk_tiempo,-1), COALESCE(ds.sk_sede,-1), COALESCE(du.sk_usuario,-1),
         COALESCE(dp.sk_proveedor,-1), COALESCE(da.sk_agente,-1),
         COALESCE(dtr.sk_tipo_recepcion,-1), COALESCE(der.sk_estado_recepcion,-1),
         pr.id_recepcion, pr.id_compra, pr.id_movimiento, pr.dias_transito, pr.unidades_esperadas,
         pr.unidades_recibidas, pr.unidades_danadas, pr.reclamos, pr.monto_reclamado_usd
  FROM dw.plata_recepcion pr
  LEFT JOIN dw.dim_tiempo dt ON pr.fecha_recepcion = dt.fecha
  LEFT JOIN dw.dim_sede ds ON pr.id_sede = ds.id_sede
  LEFT JOIN dw.dim_usuario du ON pr.id_usuario = du.id_usuario
  LEFT JOIN dw.dim_proveedor dp ON pr.id_proveedor = dp.id_proveedor
  LEFT JOIN dw.dim_agente da ON pr.id_agente = da.id_agente
  LEFT JOIN dw.dim_tipo_recepcion dtr ON pr.tipo_recepcion = dtr.tipo_recepcion
  LEFT JOIN dw.dim_estado_recepcion der ON pr.estado_recepcion = der.estado_recepcion;
  INSERT INTO dw.fact_recepcion_producto (
    sk_tiempo,sk_sede,sk_usuario,sk_producto,sk_proveedor,sk_agente,sk_tipo_recepcion,sk_estado_recepcion,
    id_detalle_recepcion,id_recepcion,cantidad_esperada,cantidad_recibida,cantidad_danada,
    cantidad_faltante,cantidad_exceso,tiene_observacion)
  SELECT COALESCE(dt.sk_tiempo,-1), COALESCE(ds.sk_sede,-1), COALESCE(du.sk_usuario,-1),
         COALESCE(dpr.sk_producto,-1), COALESCE(dp.sk_proveedor,-1), COALESCE(da.sk_agente,-1),
         COALESCE(dtr.sk_tipo_recepcion,-1), COALESCE(der.sk_estado_recepcion,-1),
         p.id_detalle_recepcion, p.id_recepcion, p.cantidad_esperada, p.cantidad_recibida, p.cantidad_danada,
         p.cantidad_faltante, p.cantidad_exceso, p.tiene_observacion
  FROM dw.plata_recepcion_producto p
  LEFT JOIN dw.dim_tiempo dt ON p.fecha_recepcion = dt.fecha
  LEFT JOIN dw.dim_sede ds ON p.id_sede = ds.id_sede
  LEFT JOIN dw.dim_usuario du ON p.id_usuario = du.id_usuario
  LEFT JOIN dw.dim_producto dpr ON p.id_producto = dpr.id_producto
  LEFT JOIN dw.dim_proveedor dp ON p.id_proveedor = dp.id_proveedor
  LEFT JOIN dw.dim_agente da ON p.id_agente = da.id_agente
  LEFT JOIN dw.dim_tipo_recepcion dtr ON p.tipo_recepcion = dtr.tipo_recepcion
  LEFT JOIN dw.dim_estado_recepcion der ON p.estado_recepcion = der.estado_recepcion;
  INSERT INTO dw.fact_reclamo (
    sk_tiempo,sk_tiempo_resolucion,sk_producto,sk_sede,sk_usuario_registra,sk_proveedor,
    sk_estado_reclamo,sk_entidad_reclamada,sk_tipo_fallo,id_reclamo,id_recepcion,cantidad,
    monto_reclamado_usd,dias_resolucion,dias_abierto,num_transiciones,resuelto,tiene_historial)
  SELECT COALESCE(dt.sk_tiempo,-1), COALESCE(dtr.sk_tiempo,-1), COALESCE(dp.sk_producto,-1),
         COALESCE(ds.sk_sede,-1), COALESCE(du.sk_usuario,-1), COALESCE(dpv.sk_proveedor,-1),
         COALESCE(der.sk_estado_reclamo,-1), COALESCE(den.sk_entidad,-1), COALESCE(dtf.sk_tipo_fallo,-1),
         pr.id_reclamo, pr.id_recepcion, pr.cantidad, pr.monto_reclamado_usd, pr.dias_resolucion,
         pr.dias_abierto, pr.num_transiciones,
         CASE WHEN pr.estado_actual IN ('Completado','Abortado','No Resuelto') THEN 1 ELSE 0 END,
         pr.tiene_historial
  FROM dw.plata_reclamo pr
  LEFT JOIN dw.dim_tiempo dt ON pr.fecha_reclamo = dt.fecha
  LEFT JOIN dw.dim_tiempo dtr ON pr.fecha_resolucion = dtr.fecha
  LEFT JOIN dw.dim_producto dp ON pr.id_producto = dp.id_producto
  LEFT JOIN dw.dim_sede ds ON pr.id_sede = ds.id_sede
  LEFT JOIN dw.dim_usuario du ON pr.id_usuario = du.id_usuario
  LEFT JOIN dw.dim_proveedor dpv ON pr.id_proveedor = dpv.id_proveedor
  LEFT JOIN dw.dim_estado_reclamo der ON pr.estado_actual = der.estado_reclamo
  LEFT JOIN dw.dim_entidad_reclamada den ON pr.entidad_reclamada = den.entidad
  LEFT JOIN dw.dim_tipo_fallo dtf ON pr.tipo_fallo = dtf.tipo_fallo;
  SELECT COUNT(*) INTO v_registros FROM dw.fact_reclamo;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Hechos Recepciones/Reclamos','OK','fact_recepcion, fact_recepcion_producto y fact_reclamo cargados',v_registros);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Hechos Recepciones/Reclamos','ERROR',SQLERRM);
  RAISE;
END; $$;
CREATE OR REPLACE PROCEDURE dw.etl_recepcion_reclamos_todo(p_con_nucleo BOOLEAN DEFAULT TRUE)
LANGUAGE plpgsql AS $$
DECLARE v_inicio TIMESTAMP := CLOCK_TIMESTAMP();
BEGIN
  IF p_con_nucleo THEN CALL dw.etl_cargar_nucleo(); END IF;
  CALL dw.etl_cargar_bronce_recepcion_reclamos();
  CALL dw.etl_cargar_plata_recepcion_reclamos();
  CALL dw.etl_cargar_dims_recepcion_reclamos();
  CALL dw.etl_cargar_hechos_recepcion_reclamos();
  INSERT INTO dw.log_etl(paso,estado,mensaje)
  VALUES ('ETL Recepciones/Reclamos Completo','OK',
          'Pipeline en '||ROUND(EXTRACT(EPOCH FROM (CLOCK_TIMESTAMP()-v_inicio))::NUMERIC,2)::TEXT||' s');
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('ETL Recepciones/Reclamos Completo','ERROR',SQLERRM);
  RAISE;
END; $$;
-- ============================================================================
-- 5. REPORTES - RECEPCIONES
-- ============================================================================
CREATE OR REPLACE VIEW dw.vw_rpt_recepciones_sede_mes AS
SELECT dt.anio, dt.mes, dt.nombre_mes, dt.anio_mes, ds.nombre_sede AS sede,
       dtr.tipo_recepcion, der.estado_recepcion,
       COUNT(*) AS recepciones,
       SUM(COALESCE(fr.unidades_esperadas,0)) AS unidades_esperadas,
       SUM(COALESCE(fr.unidades_recibidas,0)) AS unidades_recibidas,
       SUM(COALESCE(fr.unidades_danadas,0)) AS unidades_danadas,
       ROUND(AVG(fr.dias_transito),2) AS dias_transito_prom,
       MAX(fr.dias_transito) AS dias_transito_max
FROM dw.fact_recepcion fr
JOIN dw.dim_tiempo dt ON fr.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_sede ds ON fr.sk_sede=ds.sk_sede
JOIN dw.dim_tipo_recepcion dtr ON fr.sk_tipo_recepcion=dtr.sk_tipo_recepcion
JOIN dw.dim_estado_recepcion der ON fr.sk_estado_recepcion=der.sk_estado_recepcion
GROUP BY dt.anio, dt.mes, dt.nombre_mes, dt.anio_mes, ds.nombre_sede, dtr.tipo_recepcion, der.estado_recepcion
ORDER BY dt.anio, dt.mes, recepciones DESC;
CREATE OR REPLACE VIEW dw.vw_rpt_recepciones_demora_proveedor AS
SELECT dp.nombre_proveedor, COUNT(*) AS recepciones,
       ROUND(AVG(fr.dias_transito),2) AS dias_prom, MAX(fr.dias_transito) AS dias_max,
       SUM(CASE WHEN fr.dias_transito > 45 THEN 1 ELSE 0 END) AS recepciones_mas_45,
       ROUND(100.0*SUM(CASE WHEN fr.dias_transito > 45 THEN 1 ELSE 0 END)/COUNT(*),2) AS pct_con_demora
FROM dw.fact_recepcion fr JOIN dw.dim_proveedor dp ON fr.sk_proveedor=dp.sk_proveedor
WHERE fr.sk_proveedor <> -1
GROUP BY dp.nombre_proveedor ORDER BY dias_prom DESC;
CREATE OR REPLACE VIEW dw.vw_rpt_recepciones_usuario_otra_sede AS
SELECT fr.id_recepcion, ds.nombre_sede AS sede_recepcion, du.nombre_completo AS usuario,
       du.sede_asignada, dt.fecha AS fecha_recepcion
FROM dw.fact_recepcion fr
JOIN dw.dim_sede ds ON fr.sk_sede=ds.sk_sede
JOIN dw.dim_usuario du ON fr.sk_usuario=du.sk_usuario
JOIN dw.dim_tiempo dt ON fr.sk_tiempo=dt.sk_tiempo
WHERE ds.nombre_sede <> du.sede_asignada AND du.sede_asignada <> 'Sin Sede'
  AND fr.sk_sede <> -1 AND fr.sk_usuario <> -1;
-- Cumplimiento del proveedor: % de lo pedido que realmente llegó y % que llegó dañado
CREATE OR REPLACE VIEW dw.vw_rpt_recepciones_cumplimiento_proveedor AS
SELECT dt.anio_semestre, dp.nombre_proveedor AS proveedor,
       SUM(f.cantidad_esperada) AS esperadas, SUM(f.cantidad_recibida) AS recibidas,
       SUM(f.cantidad_danada) AS danadas, SUM(f.cantidad_faltante) AS faltantes,
       ROUND(100.0*SUM(f.cantidad_recibida)/NULLIF(SUM(f.cantidad_esperada),0),2) AS pct_cumplimiento,
       ROUND(100.0*SUM(f.cantidad_danada)/NULLIF(SUM(f.cantidad_recibida),0),2) AS pct_danado
FROM dw.fact_recepcion_producto f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_proveedor dp ON f.sk_proveedor=dp.sk_proveedor
JOIN dw.dim_tipo_recepcion dtr ON f.sk_tipo_recepcion=dtr.sk_tipo_recepcion
WHERE dtr.tipo_recepcion='Compra'
GROUP BY dt.anio_semestre, dp.nombre_proveedor ORDER BY dt.anio_semestre, pct_cumplimiento;
-- Calidad por producto (compras y traslados)
CREATE OR REPLACE VIEW dw.vw_rpt_recepciones_calidad_producto AS
SELECT dpr.categoria, dpr.nombre_producto, dtr.tipo_recepcion,
       SUM(f.cantidad_esperada) AS esperadas, SUM(f.cantidad_recibida) AS recibidas,
       SUM(f.cantidad_danada) AS danadas, SUM(f.cantidad_faltante) AS faltantes,
       ROUND(100.0*SUM(f.cantidad_danada)/NULLIF(SUM(f.cantidad_recibida),0),2) AS pct_danado,
       ROUND(100.0*SUM(f.cantidad_faltante)/NULLIF(SUM(f.cantidad_esperada),0),2) AS pct_faltante
FROM dw.fact_recepcion_producto f
JOIN dw.dim_producto dpr ON f.sk_producto=dpr.sk_producto
JOIN dw.dim_tipo_recepcion dtr ON f.sk_tipo_recepcion=dtr.sk_tipo_recepcion
GROUP BY dpr.categoria, dpr.nombre_producto, dtr.tipo_recepcion ORDER BY pct_danado DESC NULLS LAST;
-- ============================================================================
-- 6. REPORTES - RECLAMOS
-- ============================================================================
CREATE OR REPLACE VIEW dw.vw_rpt_reclamos_producto AS
SELECT dp.nombre_producto, dp.categoria, de.entidad AS entidad_reclamada, dtf.tipo_fallo,
       COUNT(*) AS reclamos, SUM(fr.cantidad) AS cantidad_total,
       ROUND(SUM(fr.monto_reclamado_usd),2) AS monto_total_usd,
       ROUND(AVG(fr.dias_resolucion),2) AS dias_resolucion_prom
FROM dw.fact_reclamo fr
JOIN dw.dim_producto dp ON fr.sk_producto=dp.sk_producto
JOIN dw.dim_entidad_reclamada de ON fr.sk_entidad_reclamada=de.sk_entidad
JOIN dw.dim_tipo_fallo dtf ON fr.sk_tipo_fallo=dtf.sk_tipo_fallo
GROUP BY dp.nombre_producto, dp.categoria, de.entidad, dtf.tipo_fallo ORDER BY monto_total_usd DESC NULLS LAST;
CREATE OR REPLACE VIEW dw.vw_rpt_reclamos_estado_mes AS
SELECT dt.anio, dt.mes, dt.nombre_mes, dt.anio_mes, der.estado_reclamo,
       COUNT(*) AS reclamos, ROUND(SUM(fr.monto_reclamado_usd),2) AS monto_total_usd,
       ROUND(AVG(fr.dias_resolucion),2) AS dias_resolucion_prom
FROM dw.fact_reclamo fr
JOIN dw.dim_tiempo dt ON fr.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_estado_reclamo der ON fr.sk_estado_reclamo=der.sk_estado_reclamo
GROUP BY dt.anio, dt.mes, dt.nombre_mes, dt.anio_mes, der.estado_reclamo ORDER BY dt.anio, dt.mes, der.estado_reclamo;
-- Tasa de reclamo = unidades reclamadas / unidades recibidas de ese producto (v2: antes se dividía por ventas)
CREATE OR REPLACE VIEW dw.vw_rpt_reclamos_tasa_producto AS
SELECT dp.nombre_producto,
       COALESCE(rc.recibidas,0) AS unidades_recibidas,
       COALESCE(r.reclamos,0) AS reclamos, COALESCE(r.cantidad_reclamada,0) AS cantidad_reclamada,
       CASE WHEN COALESCE(rc.recibidas,0) > 0
            THEN ROUND(COALESCE(r.cantidad_reclamada,0)::NUMERIC / rc.recibidas * 100, 2) END AS tasa_reclamo_pct
FROM dw.dim_producto dp
LEFT JOIN (SELECT sk_producto, SUM(cantidad_recibida) AS recibidas
           FROM dw.fact_recepcion_producto f JOIN dw.dim_tipo_recepcion t ON t.sk_tipo_recepcion=f.sk_tipo_recepcion
           WHERE t.tipo_recepcion='Compra' GROUP BY sk_producto) rc ON dp.sk_producto=rc.sk_producto
LEFT JOIN (SELECT sk_producto, COUNT(*) AS reclamos, SUM(cantidad) AS cantidad_reclamada
           FROM dw.fact_reclamo GROUP BY sk_producto) r ON dp.sk_producto=r.sk_producto
WHERE dp.sk_producto <> -1
ORDER BY tasa_reclamo_pct DESC NULLS LAST;
-- Reclamos por proveedor y semestre: cuánto se reclama y cuánto se resuelve
CREATE OR REPLACE VIEW dw.vw_rpt_reclamos_proveedor_semestre AS
SELECT dt.anio_semestre, dp.nombre_proveedor AS proveedor, dtf.tipo_fallo,
       COUNT(*) AS reclamos, SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.monto_reclamado_usd),2) AS monto_reclamado_usd,
       SUM(f.resuelto) AS resueltos,
       ROUND(100.0*SUM(f.resuelto)/COUNT(*),2) AS pct_resueltos,
       ROUND(AVG(f.dias_resolucion),1) AS dias_resolucion_prom
FROM dw.fact_reclamo f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_proveedor dp ON f.sk_proveedor=dp.sk_proveedor
JOIN dw.dim_tipo_fallo dtf ON f.sk_tipo_fallo=dtf.sk_tipo_fallo
GROUP BY dt.anio_semestre, dp.nombre_proveedor, dtf.tipo_fallo ORDER BY dt.anio_semestre, monto_reclamado_usd DESC NULLS LAST;
-- Antigüedad de reclamos abiertos
CREATE OR REPLACE VIEW dw.vw_rpt_reclamos_envejecimiento AS
SELECT CASE WHEN f.dias_abierto <= 7 THEN '1) 0-7 días' WHEN f.dias_abierto <= 15 THEN '2) 8-15 días'
            WHEN f.dias_abierto <= 30 THEN '3) 16-30 días' ELSE '4) más de 30 días' END AS antiguedad,
       der.estado_reclamo, COUNT(*) AS reclamos, ROUND(SUM(f.monto_reclamado_usd),2) AS monto_usd
FROM dw.fact_reclamo f JOIN dw.dim_estado_reclamo der ON f.sk_estado_reclamo=der.sk_estado_reclamo
WHERE f.resuelto = 0 GROUP BY 1, der.estado_reclamo ORDER BY 1, der.estado_reclamo;
-- ============================================================================
-- 7. AUDITORÍAS
-- ============================================================================
CREATE OR REPLACE VIEW dw.vw_aud_reclamos_sin_historial AS
SELECT r.id_reclamo, r.id_recepcion, r.estado_reclamo, r.fecha_reclamo, 'Sin filas en historial_reclamo' AS motivo
FROM dw.bronce_reclamo r
WHERE NOT EXISTS (SELECT 1 FROM dw.bronce_historial_reclamo h WHERE h.id_reclamo=r.id_reclamo);
CREATE OR REPLACE VIEW dw.vw_aud_reclamos_transiciones_invalidas AS
SELECT h.id_reclamo, h.id_usuario, h.estado_anterior, h.estado_nuevo, h.fecha_hora,
       'Transición no permitida según reglas' AS motivo
FROM dw.bronce_historial_reclamo h
WHERE NOT (
  (h.estado_anterior IS NULL AND h.estado_nuevo = 'Pendiente') OR
  (h.estado_anterior = 'Pendiente' AND h.estado_nuevo IN ('En Proceso','Abortado')) OR
  (h.estado_anterior = 'En Proceso' AND h.estado_nuevo IN ('Completado','No Resuelto','Abortado')));
-- Reclamos auto-generados que nadie completó (sin monto) y siguen abiertos
CREATE OR REPLACE VIEW dw.vw_aud_reclamos_sin_monto AS
SELECT f.id_reclamo, dp.nombre_proveedor AS proveedor, dpr.nombre_producto, der.estado_reclamo,
       f.dias_abierto, 'Reclamo sin monto reclamado (detalle pendiente de completar)' AS motivo
FROM dw.fact_reclamo f
JOIN dw.dim_estado_reclamo der ON f.sk_estado_reclamo=der.sk_estado_reclamo
JOIN dw.dim_proveedor dp ON f.sk_proveedor=dp.sk_proveedor
JOIN dw.dim_producto dpr ON f.sk_producto=dpr.sk_producto
WHERE f.monto_reclamado_usd IS NULL AND f.resuelto = 0;
CREATE OR REPLACE VIEW dw.vw_aud_reclamos_vencidos AS
SELECT f.id_reclamo, dp.nombre_proveedor AS proveedor, der.estado_reclamo, f.dias_abierto,
       f.monto_reclamado_usd, 'Reclamo abierto hace más de 30 días' AS motivo
FROM dw.fact_reclamo f
JOIN dw.dim_estado_reclamo der ON f.sk_estado_reclamo=der.sk_estado_reclamo
JOIN dw.dim_proveedor dp ON f.sk_proveedor=dp.sk_proveedor
WHERE f.resuelto = 0 AND f.dias_abierto > 30;
-- La cantidad reclamada debe coincidir con faltante + dañado de la recepción
CREATE OR REPLACE VIEW dw.vw_aud_reclamos_vs_recepcion AS
SELECT x.id_recepcion, x.reclamado, y.faltante_mas_danado,
       'Unidades reclamadas distintas a faltante + dañado de la recepción' AS motivo
FROM (SELECT id_recepcion, SUM(cantidad) AS reclamado FROM dw.fact_reclamo
      WHERE sk_estado_reclamo <> -1 GROUP BY id_recepcion) x
JOIN (SELECT id_recepcion, SUM(cantidad_faltante + cantidad_danada) AS faltante_mas_danado
      FROM dw.fact_recepcion_producto GROUP BY id_recepcion) y ON y.id_recepcion = x.id_recepcion
WHERE x.reclamado <> y.faltante_mas_danado;
CREATE OR REPLACE VIEW dw.vw_aud_recepciones_huerfanas AS
SELECT r.id_recepcion, r.id_sede, r.fecha_recepcion, r.estado_recepcion, 'Sin compra ni movimiento asociado' AS motivo
FROM dw.bronce_recepcion r
WHERE NOT EXISTS (SELECT 1 FROM dw.bronce_recepcion_compra rc WHERE rc.id_recepcion=r.id_recepcion)
  AND NOT EXISTS (SELECT 1 FROM dw.bronce_recepcion_movimiento rm WHERE rm.id_recepcion=r.id_recepcion);
CREATE OR REPLACE VIEW dw.vw_aud_recepciones_fecha_invalida AS
SELECT id_recepcion, fecha_recepcion, 'Fecha fuera de rango dim_tiempo (2020-2030)' AS motivo
FROM dw.plata_recepcion WHERE fecha_recepcion NOT BETWEEN '2020-01-01' AND '2030-12-31';
-- Estado de la recepción incongruente con lo contado
CREATE OR REPLACE VIEW dw.vw_aud_recepciones_estado_incongruente AS
SELECT fr.id_recepcion, der.estado_recepcion, fr.unidades_esperadas, fr.unidades_recibidas,
       CASE WHEN der.estado_recepcion='Completo' AND fr.unidades_recibidas < fr.unidades_esperadas
                 THEN 'Recepción Completa con unidades faltantes'
            WHEN der.estado_recepcion='Incompleto' AND fr.unidades_recibidas >= fr.unidades_esperadas AND fr.unidades_esperadas > 0
                 THEN 'Recepción Incompleta pero ya llegó todo lo esperado'
       END AS motivo
FROM dw.fact_recepcion fr JOIN dw.dim_estado_recepcion der ON fr.sk_estado_recepcion=der.sk_estado_recepcion
WHERE (der.estado_recepcion='Completo' AND fr.unidades_recibidas < fr.unidades_esperadas)
   OR (der.estado_recepcion='Incompleto' AND fr.unidades_recibidas >= fr.unidades_esperadas AND fr.unidades_esperadas > 0);
-- Recepción con productos recibidos por encima de lo esperado (exceso)
CREATE OR REPLACE VIEW dw.vw_aud_recepciones_exceso AS
SELECT f.id_recepcion, dp.nombre_producto, f.cantidad_esperada, f.cantidad_recibida,
       'Se recibió más de lo esperado' AS motivo
FROM dw.fact_recepcion_producto f JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
WHERE f.cantidad_exceso > 0;
