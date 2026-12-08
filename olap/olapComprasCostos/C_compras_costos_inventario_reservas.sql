-- ============================================================================
-- DATA WAREHOUSE v2 - ESTRELLAS 2, 3, 4 Y 6
--   Estrella 2: COMPRAS      (grano: 1 fila = 1 producto dentro de una compra)
--   Estrella 3: INVENTARIO   (fact_inventario_item: 1 fila = 1 ítem físico, estado actual)
--                            (fact_kardex: 1 fila = 1 evento de un ítem, para stock histórico)
--   Estrella 4: COSTOS Y TRASLADOS
--                            (fact_costo_producto: 1 fila = 1 producto de 1 traslado, costo landed)
--                            (fact_traslado: 1 fila = 1 movimiento, con costo_logistico_bolivia)
--                            (fact_precio_sede: 1 fila = 1 producto en 1 sede, precios vigentes)
--   Estrella 6: RESERVAS     (grano: 1 fila = 1 reserva)
-- Requiere: script A (núcleo + dimensiones conformadas) ya ejecutado.
-- ============================================================================
-- ============================================================================
-- 1. DIMENSIONES PROPIAS (tipo "junk": valores pequeños y fijos)
-- ============================================================================
CREATE TABLE IF NOT EXISTS dw.dim_tipo_evento_inv (
  sk_tipo_evento SERIAL PRIMARY KEY, tipo_evento VARCHAR(30) UNIQUE NOT NULL
);
INSERT INTO dw.dim_tipo_evento_inv(sk_tipo_evento,tipo_evento) VALUES (-1,'Desconocido') ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_tipo_evento_inv(tipo_evento)
VALUES ('Ingreso Almacén'),('Salida Traslado'),('Entrada Traslado'),('Venta') ON CONFLICT DO NOTHING;
CREATE TABLE IF NOT EXISTS dw.dim_estado_reserva (
  sk_estado_reserva SERIAL PRIMARY KEY, estado_reserva VARCHAR(30) UNIQUE NOT NULL
);
INSERT INTO dw.dim_estado_reserva(sk_estado_reserva,estado_reserva) VALUES (-1,'Desconocido') ON CONFLICT DO NOTHING;
-- ============================================================================
-- 2. CAPA PLATA
-- ============================================================================
CREATE TABLE IF NOT EXISTS dw.plata_compra_detalle (
  id_detalle_compra INT PRIMARY KEY, id_compra INT NOT NULL, factura_comercial VARCHAR(50),
  estado_pedido VARCHAR(30), id_proveedor INT, id_agente INT, id_moneda INT,
  fecha_compra DATE, id_producto INT, cantidad_unidades INT, nr_cajas INT,
  volumen_m3 DECIMAL(10,2), peso_neto_kg DECIMAL(8,2), peso_bruto_kg DECIMAL(8,2),
  tasa_cambio DECIMAL(10,4), precio_unitario_origen DECIMAL(10,2), precio_unitario_usd DECIMAL(10,2),
  flete_unitario_usd DECIMAL(9,2), honorario_unitario_usd DECIMAL(9,2),
  total_origen DECIMAL(14,2), total_usd DECIMAL(14,2), total_flete_usd DECIMAL(14,2),
  total_honorarios_usd DECIMAL(14,2), costo_almacen_unitario_usd DECIMAL(10,2),
  monto_cabecera_usd DECIMAL(12,2), aprobado BOOLEAN
);
CREATE TABLE IF NOT EXISTS dw.plata_costo_movimiento (
  id_costo_producto INT PRIMARY KEY, id_movimiento INT NOT NULL, id_producto INT NOT NULL,
  fecha_movimiento DATE, id_sede_origen INT, id_sede_destino INT, id_usuario INT,
  documento TEXT, estado_movimiento VARCHAR(30), unidades INT,
  precio_fabrica_unit_usd DECIMAL(10,4), flete_maritimo_unit_usd DECIMAL(10,4),
  honorario_unit_usd DECIMAL(10,4), arancel_unit_usd DECIMAL(10,4), iva_unit_usd DECIMAL(10,4),
  flete_terrestre_unit_usd DECIMAL(10,4), costo_final_unit_usd DECIMAL(10,4)
);
CREATE TABLE IF NOT EXISTS dw.plata_traslado (
  id_movimiento INT PRIMARY KEY, tipo_movimiento VARCHAR(50), estado_movimiento VARCHAR(30),
  id_usuario INT, id_sede_origen INT, id_sede_destino INT, documento TEXT,
  fecha_salida DATE, fecha_recepcion DATE, dias_traslado INT,
  unidades_trasladadas INT, unidades_recibidas INT, unidades_danadas INT,
  id_moneda_pago INT, tasa_cambio DECIMAL(10,4),
  flete_terrestre_usd DECIMAL(12,2), aranceles_usd DECIMAL(12,2), iva_usd DECIMAL(12,2),
  costo_logistico_total_usd DECIMAL(12,2), costo_logistico_total_origen DECIMAL(12,2),
  tiene_costo BOOLEAN NOT NULL DEFAULT FALSE
);
CREATE TABLE IF NOT EXISTS dw.plata_precio_sede (
  id_precio_producto_sede INT PRIMARY KEY, id_producto INT NOT NULL, id_sede INT NOT NULL,
  id_usuario INT, fecha_actualizacion DATE,
  precio_recomendado_ultimo_usd DECIMAL(9,2), precio_recomendado_promedio_usd DECIMAL(9,2),
  precio_recomendado_mayor_usd DECIMAL(9,2), precio_venta_usd DECIMAL(9,2),
  costo_ultimo_usd DECIMAL(10,4)
);
CREATE TABLE IF NOT EXISTS dw.plata_kardex (
  id_evento BIGSERIAL PRIMARY KEY, id_item VARCHAR(30) NOT NULL, id_producto INT,
  id_sede INT, fecha DATE, tipo_evento VARCHAR(30) NOT NULL, documento VARCHAR(40),
  cantidad INT NOT NULL, costo_unitario_usd DECIMAL(10,4)
);
CREATE TABLE IF NOT EXISTS dw.plata_reserva (
  id_reserva INT PRIMARY KEY, id_cliente INT NOT NULL, id_usuario INT NOT NULL, id_sede INT,
  fecha_reserva DATE NOT NULL, estado_reserva VARCHAR(30) NOT NULL,
  unidades INT, horas_vigencia NUMERIC(10,2), valor_reservado_usd DECIMAL(12,2)
);
-- ============================================================================
-- 3. CAPA ORO: HECHOS
-- ============================================================================
-- ---- ESTRELLA 2: COMPRAS ----
CREATE TABLE IF NOT EXISTS dw.fact_compra_detalle (
  sk_fact_compra BIGSERIAL PRIMARY KEY,
  sk_tiempo INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_producto INT NOT NULL REFERENCES dw.dim_producto(sk_producto),
  sk_proveedor INT NOT NULL REFERENCES dw.dim_proveedor(sk_proveedor),
  sk_agente INT NOT NULL REFERENCES dw.dim_agente(sk_agente),
  sk_moneda INT NOT NULL REFERENCES dw.dim_moneda(sk_moneda),
  id_compra INT NOT NULL, id_detalle_compra INT UNIQUE NOT NULL,
  factura_comercial VARCHAR(50), estado_pedido VARCHAR(30), aprobado BOOLEAN,
  cantidad_unidades INT, nr_cajas INT, volumen_m3 DECIMAL(10,2),
  peso_neto_kg DECIMAL(8,2), peso_bruto_kg DECIMAL(8,2), tasa_cambio DECIMAL(10,4),
  precio_unitario_origen DECIMAL(10,2), precio_unitario_usd DECIMAL(10,2),
  flete_unitario_usd DECIMAL(9,2), honorario_unitario_usd DECIMAL(9,2),
  costo_almacen_unitario_usd DECIMAL(10,2),
  total_origen DECIMAL(14,2), total_usd DECIMAL(14,2),
  total_flete_usd DECIMAL(14,2), total_honorarios_usd DECIMAL(14,2),
  monto_cabecera_usd DECIMAL(12,2)
);
CREATE INDEX IF NOT EXISTS ix_fact_compra_tiempo ON dw.fact_compra_detalle(sk_tiempo);
CREATE INDEX IF NOT EXISTS ix_fact_compra_proveedor ON dw.fact_compra_detalle(sk_proveedor);
CREATE INDEX IF NOT EXISTS ix_fact_compra_producto ON dw.fact_compra_detalle(sk_producto);
-- ---- ESTRELLA 3: INVENTARIO ----
CREATE TABLE IF NOT EXISTS dw.fact_inventario_item (
  sk_fact_inventario BIGSERIAL PRIMARY KEY,
  sk_producto INT NOT NULL REFERENCES dw.dim_producto(sk_producto),
  sk_sede INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_estado_item INT NOT NULL REFERENCES dw.dim_estado_item(sk_estado_item),
  sk_proveedor INT NOT NULL REFERENCES dw.dim_proveedor(sk_proveedor),
  sk_tiempo_ingreso INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_tiempo_venta INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  id_item VARCHAR(30) UNIQUE NOT NULL, id_compra INT, origen_costo VARCHAR(20),
  unidades INT NOT NULL DEFAULT 1,
  costo_unitario_usd DECIMAL(10,4), dias_en_inventario INT
);
CREATE INDEX IF NOT EXISTS ix_fact_inv_producto ON dw.fact_inventario_item(sk_producto, sk_sede);
CREATE TABLE IF NOT EXISTS dw.fact_kardex (
  sk_fact_kardex BIGSERIAL PRIMARY KEY,
  sk_tiempo INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_producto INT NOT NULL REFERENCES dw.dim_producto(sk_producto),
  sk_sede INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_tipo_evento INT NOT NULL REFERENCES dw.dim_tipo_evento_inv(sk_tipo_evento),
  id_item VARCHAR(30) NOT NULL, documento VARCHAR(40),
  cantidad INT NOT NULL,                         -- +1 entra a la sede, -1 sale de la sede
  costo_unitario_usd DECIMAL(10,4), valor_usd DECIMAL(12,2)
);
CREATE INDEX IF NOT EXISTS ix_fact_kardex_ps ON dw.fact_kardex(sk_producto, sk_sede, sk_tiempo);
-- ---- ESTRELLA 4: COSTOS Y TRASLADOS ----
CREATE TABLE IF NOT EXISTS dw.fact_costo_producto (
  sk_fact_costo BIGSERIAL PRIMARY KEY,
  sk_tiempo INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_producto INT NOT NULL REFERENCES dw.dim_producto(sk_producto),
  sk_sede_origen INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_sede_destino INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_usuario INT NOT NULL REFERENCES dw.dim_usuario(sk_usuario),
  id_costo_producto INT UNIQUE NOT NULL, id_movimiento INT NOT NULL, documento TEXT,
  unidades INT NOT NULL,
  precio_fabrica_unit_usd DECIMAL(10,4), flete_maritimo_unit_usd DECIMAL(10,4),
  honorario_unit_usd DECIMAL(10,4), arancel_unit_usd DECIMAL(10,4), iva_unit_usd DECIMAL(10,4),
  flete_terrestre_unit_usd DECIMAL(10,4), costo_final_unit_usd DECIMAL(10,4),
  costo_total_usd DECIMAL(14,2), impuestos_total_usd DECIMAL(14,2), pct_impuestos DECIMAL(7,4)
);
CREATE INDEX IF NOT EXISTS ix_fact_costo_tiempo ON dw.fact_costo_producto(sk_tiempo, sk_producto);
CREATE TABLE IF NOT EXISTS dw.fact_traslado (
  sk_fact_traslado BIGSERIAL PRIMARY KEY,
  sk_tiempo_salida INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_tiempo_recepcion INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_sede_origen INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_sede_destino INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_usuario INT NOT NULL REFERENCES dw.dim_usuario(sk_usuario),
  sk_moneda_pago INT NOT NULL REFERENCES dw.dim_moneda(sk_moneda),
  id_movimiento INT UNIQUE NOT NULL, tipo_movimiento VARCHAR(50), estado_movimiento VARCHAR(30),
  documento TEXT, tiene_costo BOOLEAN,
  unidades_trasladadas INT, unidades_recibidas INT, unidades_danadas INT, dias_traslado INT,
  tasa_cambio DECIMAL(10,4),
  flete_terrestre_usd DECIMAL(12,2), aranceles_usd DECIMAL(12,2), iva_usd DECIMAL(12,2),
  costo_logistico_total_usd DECIMAL(12,2), costo_logistico_total_origen DECIMAL(12,2)
);
CREATE TABLE IF NOT EXISTS dw.fact_precio_sede (
  sk_fact_precio BIGSERIAL PRIMARY KEY,
  sk_producto INT NOT NULL REFERENCES dw.dim_producto(sk_producto),
  sk_sede INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_usuario INT NOT NULL REFERENCES dw.dim_usuario(sk_usuario),
  sk_tiempo_actualizacion INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  id_precio_producto_sede INT UNIQUE NOT NULL,
  precio_recomendado_ultimo_usd DECIMAL(9,2), precio_recomendado_promedio_usd DECIMAL(9,2),
  precio_recomendado_mayor_usd DECIMAL(9,2), precio_venta_usd DECIMAL(9,2),
  costo_ultimo_usd DECIMAL(10,4), margen_vigente_pct DECIMAL(7,4),
  brecha_vs_recomendado_usd DECIMAL(9,2)
);
-- ---- ESTRELLA 6: RESERVAS ----
CREATE TABLE IF NOT EXISTS dw.fact_reserva (
  sk_fact_reserva BIGSERIAL PRIMARY KEY,
  sk_tiempo INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_cliente INT NOT NULL REFERENCES dw.dim_cliente(sk_cliente),
  sk_usuario INT NOT NULL REFERENCES dw.dim_usuario(sk_usuario),
  sk_sede INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_estado_reserva INT NOT NULL REFERENCES dw.dim_estado_reserva(sk_estado_reserva),
  id_reserva INT UNIQUE NOT NULL,
  unidades_reservadas INT, horas_vigencia NUMERIC(10,2),
  valor_reservado_usd DECIMAL(12,2),
  convertida_en_venta INT NOT NULL DEFAULT 0     -- 1 = estado 'Completada'
);
CREATE INDEX IF NOT EXISTS ix_fact_reserva_tiempo ON dw.fact_reserva(sk_tiempo);
-- ============================================================================
-- 4. ETL
-- ============================================================================
CREATE OR REPLACE PROCEDURE dw.etl_cargar_bronce_compras_costos()
LANGUAGE plpgsql AS $$
DECLARE v_registros INT := 0;
BEGIN
  -- Las tablas de compra/logística ya están en el núcleo; aquí van las propias de este bloque
  CALL dw.p_copiar_bronce(ARRAY['venta','detalle_venta','reserva','detalle_reserva','precio_producto_sede']);
  SELECT COUNT(*) INTO v_registros FROM dw.bronce_detalle_compra;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Bronce Compras/Costos/Inventario/Reservas','OK','Copia cruda completada',v_registros);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Bronce Compras/Costos/Inventario/Reservas','ERROR',SQLERRM);
  RAISE;
END; $$;
CREATE OR REPLACE PROCEDURE dw.etl_cargar_plata_compras_costos()
LANGUAGE plpgsql AS $$
DECLARE v_registros INT := 0;
BEGIN
  TRUNCATE dw.plata_compra_detalle, dw.plata_costo_movimiento, dw.plata_traslado,
           dw.plata_precio_sede, dw.plata_kardex, dw.plata_reserva RESTART IDENTITY;
  DELETE FROM dw.errores_calidad WHERE modulo IN ('compras','costos','inventario','reservas');
  -- ---------- Compras ----------
  INSERT INTO dw.plata_compra_detalle
  SELECT dc.id_detalle_compra, c.id_compra, TRIM(c.factura_comercial), INITCAP(TRIM(c.estado_del_pedido)),
         c.id_proveedor, c.id_agente, c.id_moneda, c.fecha_compra, dc.id_producto, dc.cantidad_unidades,
         dc.nr_cajas, ROUND(COALESCE(dc.nr_cajas,0)*COALESCE(dc.volumen_caja_m3,0),2),
         dc.peso_neto_kg, dc.peso_bruto_kg, c.tasa_cambio,
         dc.precio_unitario_origen, dc.precio_unitario_usd,
         COALESCE(dc.costo_flete_maritimo_unitario,0), COALESCE(dc.costo_flete_maritimo_honorario_unitario,0),
         ROUND(dc.cantidad_unidades*dc.precio_unitario_origen,2),
         ROUND(dc.cantidad_unidades*dc.precio_unitario_usd,2),
         ROUND(dc.cantidad_unidades*COALESCE(dc.costo_flete_maritimo_unitario,0),2),
         ROUND(dc.cantidad_unidades*COALESCE(dc.costo_flete_maritimo_honorario_unitario,0),2),
         ROUND(dc.precio_unitario_usd + COALESCE(dc.costo_flete_maritimo_unitario,0)
               + COALESCE(dc.costo_flete_maritimo_honorario_unitario,0),2),
         c.monto_total_usd,
         (dc.precio_unitario_usd > 0)
  FROM dw.bronce_detalle_compra dc
  JOIN dw.bronce_compra c ON c.id_compra = dc.id_compra
  WHERE dc.id_detalle_compra IS NOT NULL;
  INSERT INTO dw.errores_calidad(modulo,tabla_origen,id_registro,regla_incumplida,detalle)
  SELECT 'compras','bronce_compra', id_compra::TEXT, 'Compra sin detalle', 'La compra no tiene filas en detalle_compra'
  FROM dw.bronce_compra c WHERE NOT EXISTS (SELECT 1 FROM dw.bronce_detalle_compra d WHERE d.id_compra=c.id_compra);
  -- ---------- Costos landed por movimiento y producto ----------
  INSERT INTO dw.plata_costo_movimiento
  SELECT cp.id_costo_producto, cp.id_movimiento, cp.id_producto, m.fecha_hora::DATE,
         m.id_sede_origen, m.id_sede_destino, m.id_usuario, m.motivo_o_documento, m.estado,
         u.unidades,
         u.precio_fabrica, u.flete_maritimo, u.honorario,
         cp.costo_arancel_unitario_usd, cp.costo_iva_unitario_usd,
         cp.costo_flete_terrestre_unitario_usd, cp.costo_producto_final_usd
  FROM dw.bronce_costo_producto cp
  JOIN dw.bronce_movimiento m ON m.id_movimiento = cp.id_movimiento
  LEFT JOIN LATERAL (
      -- unidades del producto en el traslado y componentes ponderados por la compra de cada ítem
      SELECT SUM(x.u) AS unidades,
             SUM(x.u*x.p)/NULLIF(SUM(x.u),0) AS precio_fabrica,
             SUM(x.u*x.f)/NULLIF(SUM(x.u),0) AS flete_maritimo,
             SUM(x.u*x.h)/NULLIF(SUM(x.u),0) AS honorario
      FROM (SELECT COUNT(*) AS u, AVG(dc.precio_unitario_usd) AS p,
                   AVG(COALESCE(dc.costo_flete_maritimo_unitario,0)) AS f,
                   AVG(COALESCE(dc.costo_flete_maritimo_honorario_unitario,0)) AS h
            FROM dw.bronce_detalle_movimiento dm
            JOIN dw.bronce_item i ON i.id_item = dm.id_item
            LEFT JOIN dw.bronce_detalle_compra dc ON dc.id_compra = i.id_compra AND dc.id_producto = i.id_producto
            WHERE dm.id_movimiento = cp.id_movimiento AND i.id_producto = cp.id_producto
            GROUP BY i.id_compra) x) u ON TRUE
  WHERE cp.id_costo_producto IS NOT NULL;
  -- ---------- Traslados (incluye costo_logistico_bolivia) ----------
  INSERT INTO dw.plata_traslado
  SELECT m.id_movimiento, TRIM(m.tipo_movimiento), m.estado, m.id_usuario, m.id_sede_origen,
         m.id_sede_destino, m.motivo_o_documento, m.fecha_hora::DATE, r.fecha_recepcion,
         (r.fecha_recepcion - m.fecha_hora::DATE),
         COALESCE(q.unidades,0), COALESCE(dr.recibidas,0), COALESCE(dr.danadas,0),
         cl.id_moneda, cl.tasa_cambio,
         cl.costo_flete_terrestre_usd, cl.aranceles_aduaneros_usd, cl.costo_iva_importacion_usd,
         cl.costo_flete_terrestre_usd + cl.aranceles_aduaneros_usd + cl.costo_iva_importacion_usd,
         COALESCE(cl.costo_flete_terrestre_origen,0) + COALESCE(cl.aranceles_aduaneros_origen,0)
           + COALESCE(cl.costo_iva_importacion_origen,0),
         (cl.id_movimiento IS NOT NULL)
  FROM dw.bronce_movimiento m
  LEFT JOIN (SELECT id_movimiento, COUNT(*) AS unidades FROM dw.bronce_detalle_movimiento GROUP BY 1) q
         ON q.id_movimiento = m.id_movimiento
  LEFT JOIN dw.bronce_recepcion_movimiento rm ON rm.id_movimiento = m.id_movimiento
  LEFT JOIN dw.bronce_recepcion r ON r.id_recepcion = rm.id_recepcion
  LEFT JOIN (SELECT id_recepcion, SUM(cantidad_recibida) AS recibidas, SUM(cantidad_danada) AS danadas
             FROM dw.bronce_detalle_recepcion GROUP BY 1) dr ON dr.id_recepcion = rm.id_recepcion
  LEFT JOIN (SELECT id_movimiento, MIN(id_moneda) AS id_moneda, MAX(tasa_cambio) AS tasa_cambio,
                    SUM(costo_flete_terrestre_usd) AS costo_flete_terrestre_usd,
                    SUM(aranceles_aduaneros_usd) AS aranceles_aduaneros_usd,
                    SUM(costo_iva_importacion_usd) AS costo_iva_importacion_usd,
                    SUM(costo_flete_terrestre_origen) AS costo_flete_terrestre_origen,
                    SUM(aranceles_aduaneros_origen) AS aranceles_aduaneros_origen,
                    SUM(costo_iva_importacion_origen) AS costo_iva_importacion_origen
             FROM dw.bronce_costo_logistico_bolivia GROUP BY 1) cl ON cl.id_movimiento = m.id_movimiento
  WHERE m.id_movimiento IS NOT NULL;
  -- ---------- Precios vigentes por sede ----------
  INSERT INTO dw.plata_precio_sede
  SELECT p.id_precio_producto_sede, p.id_producto, p.id_sede, p.id_usuario, p.fecha_actualizacion::DATE,
         p.precio_recomendado_ultimo_registro_usd, p.precio_recomendado_promedio_usd,
         p.precio_recomendado_por_mayor_usd, p.precio_venta_usd, uc.costo
  FROM dw.bronce_precio_producto_sede p
  LEFT JOIN LATERAL (
      SELECT cp.costo_producto_final_usd AS costo
      FROM dw.bronce_costo_producto cp JOIN dw.bronce_movimiento m ON m.id_movimiento = cp.id_movimiento
      WHERE cp.id_producto = p.id_producto
      ORDER BY m.fecha_hora DESC, cp.id_costo_producto DESC LIMIT 1) uc ON TRUE
  WHERE COALESCE(p.activo,TRUE);
  -- ---------- Kardex (eventos de ítem) ----------
  -- 1) Ingreso al almacén: fecha y sede de la recepción de la compra del ítem
  INSERT INTO dw.plata_kardex(id_item,id_producto,id_sede,fecha,tipo_evento,documento,cantidad,costo_unitario_usd)
  SELECT i.id_item, i.id_producto, r.id_sede, r.fecha_recepcion, 'Ingreso Almacén',
         'C-'||i.id_compra, 1, pi.costo_almacen_usd
  FROM dw.bronce_item i
  JOIN dw.bronce_recepcion_compra rc ON rc.id_compra = i.id_compra
  JOIN dw.bronce_recepcion r ON r.id_recepcion = rc.id_recepcion
  LEFT JOIN dw.plata_item pi ON pi.id_item = i.id_item;
  -- 2) Salida por traslado desde la sede origen
  INSERT INTO dw.plata_kardex(id_item,id_producto,id_sede,fecha,tipo_evento,documento,cantidad,costo_unitario_usd)
  SELECT dm.id_item, i.id_producto, m.id_sede_origen, m.fecha_hora::DATE, 'Salida Traslado',
         'M-'||m.id_movimiento, -1, pi.costo_usd
  FROM dw.bronce_detalle_movimiento dm
  JOIN dw.bronce_movimiento m ON m.id_movimiento = dm.id_movimiento
  JOIN dw.bronce_item i ON i.id_item = dm.id_item
  LEFT JOIN dw.plata_item pi ON pi.id_item = dm.id_item;
  -- 3) Entrada en la sede destino: solo los ítems que efectivamente llegaron (hoy están en el destino)
  INSERT INTO dw.plata_kardex(id_item,id_producto,id_sede,fecha,tipo_evento,documento,cantidad,costo_unitario_usd)
  SELECT dm.id_item, i.id_producto, m.id_sede_destino, r.fecha_recepcion, 'Entrada Traslado',
         'M-'||m.id_movimiento, 1, pi.costo_usd
  FROM dw.bronce_detalle_movimiento dm
  JOIN dw.bronce_movimiento m ON m.id_movimiento = dm.id_movimiento
  JOIN dw.bronce_recepcion_movimiento rm ON rm.id_movimiento = m.id_movimiento
  JOIN dw.bronce_recepcion r ON r.id_recepcion = rm.id_recepcion
  JOIN dw.bronce_item i ON i.id_item = dm.id_item AND i.id_sede = m.id_sede_destino
  LEFT JOIN dw.plata_item pi ON pi.id_item = dm.id_item;
  -- 4) Venta
  INSERT INTO dw.plata_kardex(id_item,id_producto,id_sede,fecha,tipo_evento,documento,cantidad,costo_unitario_usd)
  SELECT TRIM(dv.id_item), i.id_producto, v.id_sede, v.fecha_venta, 'Venta',
         'V-'||v.id_venta, -1, pi.costo_usd
  FROM dw.bronce_detalle_venta dv
  JOIN dw.bronce_venta v ON v.id_venta = dv.id_venta
  LEFT JOIN dw.bronce_item i ON i.id_item = TRIM(dv.id_item)
  LEFT JOIN dw.plata_item pi ON pi.id_item = TRIM(dv.id_item);
  -- ---------- Reservas ----------
  INSERT INTO dw.plata_reserva
  SELECT r.id_reserva, r.id_cliente, r.id_usuario, x.id_sede, r.fecha_reserva::DATE,
         INITCAP(TRIM(r.estado_reserva)), x.unidades,
         ROUND(EXTRACT(EPOCH FROM (r.fecha_vencimiento - r.fecha_reserva))/3600.0, 2),
         x.valor
  FROM dw.bronce_reserva r
  LEFT JOIN LATERAL (
      SELECT MIN(i.id_sede) AS id_sede, COUNT(*) AS unidades,
             SUM(COALESCE(pp.precio_venta_usd, pp.precio_recomendado_ultimo_registro_usd, 0)) AS valor
      FROM dw.bronce_detalle_reserva dr
      JOIN dw.bronce_item i ON i.id_item = dr.id_item
      LEFT JOIN dw.bronce_precio_producto_sede pp
             ON pp.id_producto = i.id_producto AND pp.id_sede = i.id_sede AND COALESCE(pp.activo,TRUE)
      WHERE dr.id_reserva = r.id_reserva) x ON TRUE
  WHERE r.id_reserva IS NOT NULL;
  SELECT COUNT(*) INTO v_registros FROM dw.plata_kardex;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Plata Compras/Costos/Inventario/Reservas','OK','Limpieza completada (eventos de kardex)',v_registros);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Plata Compras/Costos/Inventario/Reservas','ERROR',SQLERRM);
  RAISE;
END; $$;
CREATE OR REPLACE PROCEDURE dw.etl_cargar_dims_compras_costos()
LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO dw.dim_estado_reserva(estado_reserva)
  SELECT DISTINCT estado_reserva FROM dw.plata_reserva
  ON CONFLICT (estado_reserva) DO NOTHING;
END; $$;
CREATE OR REPLACE PROCEDURE dw.etl_cargar_hechos_compras_costos()
LANGUAGE plpgsql AS $$
DECLARE v_n INT;
BEGIN
  TRUNCATE dw.fact_compra_detalle, dw.fact_inventario_item, dw.fact_kardex, dw.fact_costo_producto,
           dw.fact_traslado, dw.fact_precio_sede, dw.fact_reserva RESTART IDENTITY;
  -- E2 Compras
  INSERT INTO dw.fact_compra_detalle (
    sk_tiempo,sk_producto,sk_proveedor,sk_agente,sk_moneda,id_compra,id_detalle_compra,
    factura_comercial,estado_pedido,aprobado,cantidad_unidades,nr_cajas,volumen_m3,peso_neto_kg,
    peso_bruto_kg,tasa_cambio,precio_unitario_origen,precio_unitario_usd,flete_unitario_usd,
    honorario_unitario_usd,costo_almacen_unitario_usd,total_origen,total_usd,total_flete_usd,
    total_honorarios_usd,monto_cabecera_usd)
  SELECT COALESCE(dt.sk_tiempo,-1), COALESCE(dp.sk_producto,-1), COALESCE(dv.sk_proveedor,-1),
         COALESCE(da.sk_agente,-1), COALESCE(dm.sk_moneda,-1),
         p.id_compra, p.id_detalle_compra, p.factura_comercial, p.estado_pedido, p.aprobado,
         p.cantidad_unidades, p.nr_cajas, p.volumen_m3, p.peso_neto_kg, p.peso_bruto_kg, p.tasa_cambio,
         p.precio_unitario_origen, p.precio_unitario_usd, p.flete_unitario_usd, p.honorario_unitario_usd,
         p.costo_almacen_unitario_usd, p.total_origen, p.total_usd, p.total_flete_usd,
         p.total_honorarios_usd, p.monto_cabecera_usd
  FROM dw.plata_compra_detalle p
  LEFT JOIN dw.dim_tiempo dt ON dt.fecha = p.fecha_compra
  LEFT JOIN dw.dim_producto dp ON dp.id_producto = p.id_producto
  LEFT JOIN dw.dim_proveedor dv ON dv.id_proveedor = p.id_proveedor
  LEFT JOIN dw.dim_agente da ON da.id_agente = p.id_agente
  LEFT JOIN dw.dim_moneda dm ON dm.id_moneda = p.id_moneda;
  -- E3 Inventario (estado actual del ítem)
  INSERT INTO dw.fact_inventario_item (
    sk_producto,sk_sede,sk_estado_item,sk_proveedor,sk_tiempo_ingreso,sk_tiempo_venta,
    id_item,id_compra,origen_costo,unidades,costo_unitario_usd,dias_en_inventario)
  SELECT COALESCE(dp.sk_producto,-1), COALESCE(ds.sk_sede,-1), COALESCE(de.sk_estado_item,-1),
         COALESCE(dv.sk_proveedor,-1), COALESCE(dti.sk_tiempo,-1), COALESCE(dtv.sk_tiempo,-1),
         pi.id_item, pi.id_compra, pi.origen_costo, 1, pi.costo_usd,
         (COALESCE(vt.fecha_venta, CURRENT_DATE) - pi.fecha_ingreso)
  FROM dw.plata_item pi
  LEFT JOIN LATERAL (SELECT v.fecha_venta FROM dw.bronce_detalle_venta d JOIN dw.bronce_venta v ON v.id_venta=d.id_venta
                     WHERE TRIM(d.id_item)=pi.id_item ORDER BY v.fecha_venta DESC LIMIT 1) vt ON TRUE
  LEFT JOIN dw.dim_producto dp ON dp.id_producto = pi.id_producto
  LEFT JOIN dw.dim_sede ds ON ds.id_sede = pi.id_sede
  LEFT JOIN dw.dim_estado_item de ON de.id_estado = pi.id_estado
  LEFT JOIN dw.dim_proveedor dv ON dv.id_proveedor = pi.id_proveedor
  LEFT JOIN dw.dim_tiempo dti ON dti.fecha = pi.fecha_ingreso
  LEFT JOIN dw.dim_tiempo dtv ON dtv.fecha = vt.fecha_venta;
  INSERT INTO dw.fact_kardex (sk_tiempo,sk_producto,sk_sede,sk_tipo_evento,id_item,documento,
                              cantidad,costo_unitario_usd,valor_usd)
  SELECT COALESCE(dt.sk_tiempo,-1), COALESCE(dp.sk_producto,-1), COALESCE(ds.sk_sede,-1),
         COALESCE(te.sk_tipo_evento,-1), k.id_item, k.documento, k.cantidad, k.costo_unitario_usd,
         ROUND(k.cantidad*COALESCE(k.costo_unitario_usd,0),2)
  FROM dw.plata_kardex k
  LEFT JOIN dw.dim_tiempo dt ON dt.fecha = k.fecha
  LEFT JOIN dw.dim_producto dp ON dp.id_producto = k.id_producto
  LEFT JOIN dw.dim_sede ds ON ds.id_sede = k.id_sede
  LEFT JOIN dw.dim_tipo_evento_inv te ON te.tipo_evento = k.tipo_evento;
  -- E4 Costos y traslados
  INSERT INTO dw.fact_costo_producto (
    sk_tiempo,sk_producto,sk_sede_origen,sk_sede_destino,sk_usuario,id_costo_producto,id_movimiento,
    documento,unidades,precio_fabrica_unit_usd,flete_maritimo_unit_usd,honorario_unit_usd,
    arancel_unit_usd,iva_unit_usd,flete_terrestre_unit_usd,costo_final_unit_usd,
    costo_total_usd,impuestos_total_usd,pct_impuestos)
  SELECT COALESCE(dt.sk_tiempo,-1), COALESCE(dp.sk_producto,-1), COALESCE(dso.sk_sede,-1),
         COALESCE(dsd.sk_sede,-1), COALESCE(du.sk_usuario,-1),
         c.id_costo_producto, c.id_movimiento, c.documento, COALESCE(c.unidades,0),
         c.precio_fabrica_unit_usd, c.flete_maritimo_unit_usd, c.honorario_unit_usd,
         c.arancel_unit_usd, c.iva_unit_usd, c.flete_terrestre_unit_usd, c.costo_final_unit_usd,
         ROUND(COALESCE(c.unidades,0)*c.costo_final_unit_usd,2),
         ROUND(COALESCE(c.unidades,0)*(COALESCE(c.arancel_unit_usd,0)+COALESCE(c.iva_unit_usd,0)),2),
         ROUND((COALESCE(c.arancel_unit_usd,0)+COALESCE(c.iva_unit_usd,0))/NULLIF(c.costo_final_unit_usd,0),4)
  FROM dw.plata_costo_movimiento c
  LEFT JOIN dw.dim_tiempo dt ON dt.fecha = c.fecha_movimiento
  LEFT JOIN dw.dim_producto dp ON dp.id_producto = c.id_producto
  LEFT JOIN dw.dim_sede dso ON dso.id_sede = c.id_sede_origen
  LEFT JOIN dw.dim_sede dsd ON dsd.id_sede = c.id_sede_destino
  LEFT JOIN dw.dim_usuario du ON du.id_usuario = c.id_usuario;
  INSERT INTO dw.fact_traslado (
    sk_tiempo_salida,sk_tiempo_recepcion,sk_sede_origen,sk_sede_destino,sk_usuario,sk_moneda_pago,
    id_movimiento,tipo_movimiento,estado_movimiento,documento,tiene_costo,unidades_trasladadas,
    unidades_recibidas,unidades_danadas,dias_traslado,tasa_cambio,flete_terrestre_usd,aranceles_usd,
    iva_usd,costo_logistico_total_usd,costo_logistico_total_origen)
  SELECT COALESCE(dts.sk_tiempo,-1), COALESCE(dtr.sk_tiempo,-1), COALESCE(dso.sk_sede,-1),
         COALESCE(dsd.sk_sede,-1), COALESCE(du.sk_usuario,-1), COALESCE(dm.sk_moneda,-1),
         t.id_movimiento, t.tipo_movimiento, t.estado_movimiento, t.documento, t.tiene_costo,
         t.unidades_trasladadas, t.unidades_recibidas, t.unidades_danadas, t.dias_traslado,
         t.tasa_cambio, t.flete_terrestre_usd, t.aranceles_usd, t.iva_usd,
         t.costo_logistico_total_usd, t.costo_logistico_total_origen
  FROM dw.plata_traslado t
  LEFT JOIN dw.dim_tiempo dts ON dts.fecha = t.fecha_salida
  LEFT JOIN dw.dim_tiempo dtr ON dtr.fecha = t.fecha_recepcion
  LEFT JOIN dw.dim_sede dso ON dso.id_sede = t.id_sede_origen
  LEFT JOIN dw.dim_sede dsd ON dsd.id_sede = t.id_sede_destino
  LEFT JOIN dw.dim_usuario du ON du.id_usuario = t.id_usuario
  LEFT JOIN dw.dim_moneda dm ON dm.id_moneda = t.id_moneda_pago;
  INSERT INTO dw.fact_precio_sede (
    sk_producto,sk_sede,sk_usuario,sk_tiempo_actualizacion,id_precio_producto_sede,
    precio_recomendado_ultimo_usd,precio_recomendado_promedio_usd,precio_recomendado_mayor_usd,
    precio_venta_usd,costo_ultimo_usd,margen_vigente_pct,brecha_vs_recomendado_usd)
  SELECT COALESCE(dp.sk_producto,-1), COALESCE(ds.sk_sede,-1), COALESCE(du.sk_usuario,-1),
         COALESCE(dt.sk_tiempo,-1), p.id_precio_producto_sede,
         p.precio_recomendado_ultimo_usd, p.precio_recomendado_promedio_usd,
         p.precio_recomendado_mayor_usd, p.precio_venta_usd, p.costo_ultimo_usd,
         CASE WHEN p.precio_venta_usd > 0 AND p.costo_ultimo_usd IS NOT NULL
              THEN ROUND((p.precio_venta_usd - p.costo_ultimo_usd)/p.precio_venta_usd,4) END,
         CASE WHEN p.precio_venta_usd IS NOT NULL
              THEN p.precio_venta_usd - COALESCE(p.precio_recomendado_ultimo_usd,0) END
  FROM dw.plata_precio_sede p
  LEFT JOIN dw.dim_producto dp ON dp.id_producto = p.id_producto
  LEFT JOIN dw.dim_sede ds ON ds.id_sede = p.id_sede
  LEFT JOIN dw.dim_usuario du ON du.id_usuario = p.id_usuario
  LEFT JOIN dw.dim_tiempo dt ON dt.fecha = p.fecha_actualizacion;
  -- E6 Reservas
  INSERT INTO dw.fact_reserva (sk_tiempo,sk_cliente,sk_usuario,sk_sede,sk_estado_reserva,id_reserva,
                               unidades_reservadas,horas_vigencia,valor_reservado_usd,convertida_en_venta)
  SELECT COALESCE(dt.sk_tiempo,-1), COALESCE(dc.sk_cliente,-1), COALESCE(du.sk_usuario,-1),
         COALESCE(ds.sk_sede,-1), COALESCE(de.sk_estado_reserva,-1),
         r.id_reserva, r.unidades, r.horas_vigencia, r.valor_reservado_usd,
         CASE WHEN r.estado_reserva = 'Completada' THEN 1 ELSE 0 END
  FROM dw.plata_reserva r
  LEFT JOIN dw.dim_tiempo dt ON dt.fecha = r.fecha_reserva
  LEFT JOIN dw.dim_cliente dc ON dc.id_cliente = r.id_cliente
  LEFT JOIN dw.dim_usuario du ON du.id_usuario = r.id_usuario
  LEFT JOIN dw.dim_sede ds ON ds.id_sede = r.id_sede
  LEFT JOIN dw.dim_estado_reserva de ON de.estado_reserva = r.estado_reserva;
  SELECT COUNT(*) INTO v_n FROM dw.fact_compra_detalle;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Hechos Compras/Costos/Inventario/Reservas','OK','7 tablas de hechos cargadas (filas = fact_compra_detalle)',v_n);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Hechos Compras/Costos/Inventario/Reservas','ERROR',SQLERRM);
  RAISE;
END; $$;
CREATE OR REPLACE PROCEDURE dw.etl_compras_costos_todo(p_con_nucleo BOOLEAN DEFAULT TRUE)
LANGUAGE plpgsql AS $$
DECLARE v_inicio TIMESTAMP := CLOCK_TIMESTAMP();
BEGIN
  IF p_con_nucleo THEN CALL dw.etl_cargar_nucleo(); END IF;
  CALL dw.etl_cargar_bronce_compras_costos();
  CALL dw.etl_cargar_plata_compras_costos();
  CALL dw.etl_cargar_dims_compras_costos();
  CALL dw.etl_cargar_hechos_compras_costos();
  INSERT INTO dw.log_etl(paso,estado,mensaje)
  VALUES ('ETL Compras/Costos/Inventario/Reservas Completo','OK',
          'Pipeline en '||ROUND(EXTRACT(EPOCH FROM (CLOCK_TIMESTAMP()-v_inicio))::NUMERIC,2)::TEXT||' s');
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('ETL Compras/Costos/Inventario/Reservas Completo','ERROR',SQLERRM);
  RAISE;
END; $$;
-- ============================================================================
-- 5. REPORTES - COMPRAS
-- ============================================================================
-- RC1: Compras por proveedor y semestre
CREATE OR REPLACE VIEW dw.vw_rpt_compras_proveedor_semestre AS
SELECT dt.anio_semestre, dv.nombre_proveedor AS proveedor,
       COUNT(DISTINCT f.id_compra) AS compras, SUM(f.cantidad_unidades) AS unidades,
       ROUND(SUM(f.total_usd),2) AS compra_usd, ROUND(SUM(f.total_flete_usd),2) AS flete_maritimo_usd,
       ROUND(SUM(f.total_honorarios_usd),2) AS honorarios_usd,
       ROUND(SUM(f.total_usd+f.total_flete_usd+f.total_honorarios_usd),2) AS costo_puesto_almacen_usd,
       ROUND(SUM(f.total_usd)/NULLIF(SUM(f.cantidad_unidades),0),2) AS precio_prom_unitario_usd
FROM dw.fact_compra_detalle f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_proveedor dv ON f.sk_proveedor=dv.sk_proveedor
WHERE f.aprobado
GROUP BY dt.anio_semestre, dv.nombre_proveedor ORDER BY dt.anio_semestre, compra_usd DESC;
-- RC2: Evolución del precio de compra por producto (variación contra la compra anterior)
CREATE OR REPLACE VIEW dw.vw_rpt_compras_precio_producto AS
SELECT dp.nombre_producto, dt.fecha AS fecha_compra, f.id_compra, dv.nombre_proveedor AS proveedor,
       f.precio_unitario_usd, f.costo_almacen_unitario_usd,
       ROUND(100.0*(f.precio_unitario_usd/NULLIF(LAG(f.precio_unitario_usd) OVER w,0)-1),2) AS var_precio_vs_compra_anterior_pct
FROM dw.fact_compra_detalle f
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_proveedor dv ON f.sk_proveedor=dv.sk_proveedor
WHERE f.aprobado
WINDOW w AS (PARTITION BY f.sk_producto ORDER BY dt.fecha, f.id_compra)
ORDER BY dp.nombre_producto, dt.fecha;
-- RC3: Agentes logísticos: costo de flete y honorarios sobre el valor de la mercadería
CREATE OR REPLACE VIEW dw.vw_rpt_compras_agente AS
SELECT da.nombre_agente AS agente, COUNT(DISTINCT f.id_compra) AS compras,
       ROUND(SUM(f.total_usd),2) AS mercaderia_usd, ROUND(SUM(f.total_flete_usd),2) AS flete_usd,
       ROUND(SUM(f.total_honorarios_usd),2) AS honorarios_usd,
       ROUND(100.0*SUM(f.total_flete_usd)/NULLIF(SUM(f.total_usd),0),2) AS flete_pct_mercaderia,
       ROUND(100.0*SUM(f.total_honorarios_usd)/NULLIF(SUM(f.total_usd),0),2) AS honorario_pct_mercaderia,
       ROUND(SUM(f.volumen_m3),2) AS volumen_m3, ROUND(SUM(f.total_flete_usd)/NULLIF(SUM(f.volumen_m3),0),2) AS flete_por_m3_usd
FROM dw.fact_compra_detalle f JOIN dw.dim_agente da ON f.sk_agente=da.sk_agente
WHERE f.aprobado GROUP BY da.nombre_agente ORDER BY mercaderia_usd DESC;
-- RC4: Compras por moneda de facturación y tasa promedio ponderada
CREATE OR REPLACE VIEW dw.vw_rpt_compras_moneda AS
SELECT dt.anio, dm.codigo_iso AS moneda, COUNT(DISTINCT f.id_compra) AS compras,
       ROUND(SUM(f.total_origen),2) AS total_origen, ROUND(SUM(f.total_usd),2) AS total_usd,
       ROUND(SUM(f.total_origen)/NULLIF(SUM(f.total_usd),0),4) AS tasa_promedio_ponderada
FROM dw.fact_compra_detalle f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_moneda dm ON f.sk_moneda=dm.sk_moneda
WHERE f.aprobado GROUP BY dt.anio, dm.codigo_iso ORDER BY dt.anio, total_usd DESC;
-- ============================================================================
-- 6. REPORTES - COSTOS Y TRASLADOS
-- ============================================================================
-- RK1: Composición del costo landed por producto (ponderado por unidades trasladadas)
CREATE OR REPLACE VIEW dw.vw_rpt_costo_composicion_producto AS
SELECT dp.categoria, dp.nombre_producto, SUM(f.unidades) AS unidades,
       ROUND(SUM(f.unidades*f.precio_fabrica_unit_usd)/NULLIF(SUM(f.unidades),0),2) AS precio_fabrica,
       ROUND(SUM(f.unidades*f.flete_maritimo_unit_usd)/NULLIF(SUM(f.unidades),0),2) AS flete_maritimo,
       ROUND(SUM(f.unidades*f.honorario_unit_usd)/NULLIF(SUM(f.unidades),0),2) AS honorarios,
       ROUND(SUM(f.unidades*f.arancel_unit_usd)/NULLIF(SUM(f.unidades),0),2) AS arancel,
       ROUND(SUM(f.unidades*f.iva_unit_usd)/NULLIF(SUM(f.unidades),0),2) AS iva_importacion,
       ROUND(SUM(f.unidades*f.flete_terrestre_unit_usd)/NULLIF(SUM(f.unidades),0),2) AS flete_terrestre,
       ROUND(SUM(f.costo_total_usd)/NULLIF(SUM(f.unidades),0),2) AS costo_final,
       ROUND(100.0*SUM(f.impuestos_total_usd)/NULLIF(SUM(f.costo_total_usd),0),2) AS impuestos_pct_costo
FROM dw.fact_costo_producto f JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
GROUP BY dp.categoria, dp.nombre_producto ORDER BY dp.categoria, costo_final DESC;
-- RK2: Traslados por ruta y semestre
CREATE OR REPLACE VIEW dw.vw_rpt_traslados_ruta_semestre AS
SELECT dt.anio_semestre, dso.nombre_sede AS origen, dsd.nombre_sede AS destino,
       COUNT(*) AS traslados, SUM(f.unidades_trasladadas) AS unidades,
       ROUND(AVG(f.dias_traslado),1) AS dias_prom,
       ROUND(SUM(f.costo_logistico_total_usd),2) AS costo_logistico_usd,
       ROUND(SUM(f.costo_logistico_total_usd)/NULLIF(SUM(f.unidades_trasladadas),0),2) AS costo_logistico_por_unidad_usd,
       ROUND(SUM(f.costo_logistico_total_origen),2) AS costo_logistico_bob
FROM dw.fact_traslado f
JOIN dw.dim_tiempo dt ON f.sk_tiempo_salida=dt.sk_tiempo
JOIN dw.dim_sede dso ON f.sk_sede_origen=dso.sk_sede
JOIN dw.dim_sede dsd ON f.sk_sede_destino=dsd.sk_sede
GROUP BY dt.anio_semestre, dso.nombre_sede, dsd.nombre_sede ORDER BY dt.anio_semestre, costo_logistico_usd DESC;
-- RK3: Margen vigente (precio fijado por el Manager vs costo landed) por sede
CREATE OR REPLACE VIEW dw.vw_rpt_margen_vigente AS
SELECT ds.nombre_sede AS sede, dp.categoria, dp.nombre_producto,
       f.costo_ultimo_usd, f.precio_recomendado_ultimo_usd, f.precio_recomendado_mayor_usd,
       f.precio_venta_usd, ROUND(100*f.margen_vigente_pct,2) AS margen_vigente_pct,
       dp.margen_categoria_pct*100 AS margen_objetivo_pct, f.brecha_vs_recomendado_usd
FROM dw.fact_precio_sede f
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
ORDER BY ds.nombre_sede, dp.categoria, dp.nombre_producto;
-- ============================================================================
-- 7. REPORTES - INVENTARIO
-- ============================================================================
-- RI1: Stock actual por sede y producto, desglosado por estado, con alerta de reabastecimiento
CREATE OR REPLACE VIEW dw.vw_rpt_stock_actual AS
SELECT ds.nombre_sede AS sede, dp.categoria, dp.nombre_producto,
       SUM(CASE WHEN de.nombre_estado='Disponible'  THEN f.unidades ELSE 0 END) AS disponible,
       SUM(CASE WHEN de.nombre_estado='Reservado'   THEN f.unidades ELSE 0 END) AS reservado,
       SUM(CASE WHEN de.nombre_estado='En Tránsito' THEN f.unidades ELSE 0 END) AS en_transito,
       SUM(CASE WHEN de.nombre_estado='Bloqueado'   THEN f.unidades ELSE 0 END) AS bloqueado,
       SUM(CASE WHEN de.nombre_estado='Vendido'     THEN f.unidades ELSE 0 END) AS vendido,
       dp.stock_minimo,
       ROUND(SUM(CASE WHEN de.nombre_estado IN ('Disponible','Reservado','En Tránsito','Bloqueado')
                      THEN f.unidades*COALESCE(f.costo_unitario_usd,0) ELSE 0 END),2) AS valor_inventario_usd,
       CASE WHEN SUM(CASE WHEN de.nombre_estado='Disponible' THEN f.unidades ELSE 0 END) < COALESCE(dp.stock_minimo,0)
            THEN 'REABASTECER' ELSE 'OK' END AS alerta
FROM dw.fact_inventario_item f
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
JOIN dw.dim_estado_item de ON f.sk_estado_item=de.sk_estado_item
GROUP BY ds.nombre_sede, dp.categoria, dp.nombre_producto, dp.stock_minimo
ORDER BY ds.nombre_sede, dp.categoria, dp.nombre_producto;
-- RI2: Antigüedad del inventario (solo lo que sigue en stock)
CREATE OR REPLACE VIEW dw.vw_rpt_antiguedad_inventario AS
SELECT ds.nombre_sede AS sede, dp.categoria,
       CASE WHEN f.dias_en_inventario <= 30 THEN '1) 0-30 días'
            WHEN f.dias_en_inventario <= 60 THEN '2) 31-60 días'
            WHEN f.dias_en_inventario <= 90 THEN '3) 61-90 días'
            ELSE '4) más de 90 días' END AS antiguedad,
       SUM(f.unidades) AS unidades, ROUND(SUM(f.unidades*COALESCE(f.costo_unitario_usd,0)),2) AS capital_inmovilizado_usd
FROM dw.fact_inventario_item f
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
JOIN dw.dim_estado_item de ON f.sk_estado_item=de.sk_estado_item
WHERE de.nombre_estado IN ('Disponible','Reservado','Bloqueado')
GROUP BY ds.nombre_sede, dp.categoria, 3 ORDER BY ds.nombre_sede, dp.categoria, 3;
-- RI3: Rotación: días promedio entre el ingreso al almacén y la venta (cruza Inventario con Ventas)
CREATE OR REPLACE VIEW dw.vw_rpt_rotacion_producto AS
SELECT dp.categoria, dp.nombre_producto,
       COUNT(*) FILTER (WHERE de.nombre_estado='Vendido') AS vendidos,
       ROUND(AVG(f.dias_en_inventario) FILTER (WHERE de.nombre_estado='Vendido'),1) AS dias_prom_hasta_venta,
       COUNT(*) FILTER (WHERE de.nombre_estado IN ('Disponible','Reservado')) AS en_stock,
       ROUND(100.0*COUNT(*) FILTER (WHERE de.nombre_estado='Vendido')/NULLIF(COUNT(*),0),2) AS pct_vendido
FROM dw.fact_inventario_item f
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
JOIN dw.dim_estado_item de ON f.sk_estado_item=de.sk_estado_item
GROUP BY dp.categoria, dp.nombre_producto ORDER BY dias_prom_hasta_venta DESC NULLS LAST;
-- RI4: Kardex con stock acumulado por sede y producto (stock a cualquier fecha)
CREATE OR REPLACE VIEW dw.vw_rpt_kardex AS
SELECT ds.nombre_sede AS sede, dp.nombre_producto, dt.fecha, te.tipo_evento, k.documento,
       SUM(k.cantidad) AS movimiento,
       SUM(SUM(k.cantidad)) OVER (PARTITION BY k.sk_sede, k.sk_producto
                                  ORDER BY dt.fecha, te.tipo_evento, k.documento) AS stock_acumulado
FROM dw.fact_kardex k
JOIN dw.dim_sede ds ON k.sk_sede=ds.sk_sede
JOIN dw.dim_producto dp ON k.sk_producto=dp.sk_producto
JOIN dw.dim_tiempo dt ON k.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_tipo_evento_inv te ON k.sk_tipo_evento=te.sk_tipo_evento
GROUP BY k.sk_sede, k.sk_producto, ds.nombre_sede, dp.nombre_producto, dt.fecha, te.tipo_evento, k.documento
ORDER BY ds.nombre_sede, dp.nombre_producto, dt.fecha, te.tipo_evento;
-- ============================================================================
-- 8. REPORTES - RESERVAS
-- ============================================================================
CREATE OR REPLACE VIEW dw.vw_rpt_reservas_mes AS
SELECT dt.anio_mes, de.estado_reserva, COUNT(*) AS reservas, SUM(f.unidades_reservadas) AS unidades,
       ROUND(SUM(f.valor_reservado_usd),2) AS valor_usd,
       ROUND(AVG(f.horas_vigencia),1) AS horas_vigencia_prom
FROM dw.fact_reserva f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_estado_reserva de ON f.sk_estado_reserva=de.sk_estado_reserva
GROUP BY dt.anio_mes, de.estado_reserva ORDER BY dt.anio_mes, de.estado_reserva;
CREATE OR REPLACE VIEW dw.vw_rpt_reservas_vendedor AS
SELECT du.nombre_completo AS vendedor, ds.nombre_sede AS sede, COUNT(*) AS reservas,
       SUM(f.convertida_en_venta) AS convertidas,
       ROUND(100.0*SUM(f.convertida_en_venta)/COUNT(*),2) AS tasa_conversion_pct,
       ROUND(SUM(f.valor_reservado_usd) FILTER (WHERE f.convertida_en_venta=1),2) AS valor_convertido_usd
FROM dw.fact_reserva f
JOIN dw.dim_usuario du ON f.sk_usuario=du.sk_usuario
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
GROUP BY du.nombre_completo, ds.nombre_sede ORDER BY tasa_conversion_pct DESC;
-- ============================================================================
-- 9. AUDITORÍAS
-- ============================================================================
-- Compras: cabecera vs suma de líneas (tolerancia por redondeo: 0.05 USD por línea)
CREATE OR REPLACE VIEW dw.vw_aud_compras_cuadre AS
SELECT f.id_compra, MAX(f.factura_comercial) AS factura, MAX(f.monto_cabecera_usd) AS monto_cabecera_usd,
       ROUND(SUM(f.total_usd),2) AS suma_lineas_usd,
       ROUND(MAX(f.monto_cabecera_usd)-SUM(f.total_usd),2) AS diferencia_usd,
       CASE WHEN ABS(MAX(f.monto_cabecera_usd)-SUM(f.total_usd)) > 0.05*COUNT(*) THEN 'DESCUADRE' ELSE 'OK' END AS estado
FROM dw.fact_compra_detalle f WHERE f.aprobado GROUP BY f.id_compra;
CREATE OR REPLACE VIEW dw.vw_aud_compras_estancadas AS
SELECT DISTINCT f.id_compra, f.factura_comercial, f.estado_pedido, dt.fecha AS fecha_compra,
       (CURRENT_DATE - dt.fecha) AS dias_desde_compra,
       CASE WHEN f.estado_pedido='Pendiente' THEN 'Pendiente de aprobación hace más de 15 días'
            ELSE 'Por llegar hace más de 75 días' END AS motivo
FROM dw.fact_compra_detalle f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
WHERE (f.estado_pedido='Pendiente' AND CURRENT_DATE - dt.fecha > 15)
   OR (f.estado_pedido='Por Llegar' AND CURRENT_DATE - dt.fecha > 75);
-- Costos y precios
CREATE OR REPLACE VIEW dw.vw_aud_precio_bajo_costo AS
SELECT ds.nombre_sede AS sede, dp.nombre_producto, f.precio_venta_usd, f.costo_ultimo_usd,
       'Precio de venta menor al costo landed' AS motivo
FROM dw.fact_precio_sede f JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
WHERE f.precio_venta_usd < f.costo_ultimo_usd;
CREATE OR REPLACE VIEW dw.vw_aud_precio_sin_fijar AS
SELECT ds.nombre_sede AS sede, dp.nombre_producto, f.precio_recomendado_ultimo_usd,
       'El Manager aún no fijó el precio de venta' AS motivo
FROM dw.fact_precio_sede f JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
WHERE f.precio_venta_usd IS NULL;
CREATE OR REPLACE VIEW dw.vw_aud_precio_bajo_recomendado AS
SELECT ds.nombre_sede AS sede, dp.nombre_producto, f.precio_venta_usd, f.precio_recomendado_ultimo_usd,
       f.brecha_vs_recomendado_usd, 'Precio fijado por debajo del recomendado (margen de categoría)' AS motivo
FROM dw.fact_precio_sede f JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
WHERE f.precio_venta_usd < f.precio_recomendado_ultimo_usd;
CREATE OR REPLACE VIEW dw.vw_aud_traslados AS
SELECT f.id_movimiento, f.documento, f.estado_movimiento, f.unidades_trasladadas, f.unidades_recibidas,
       f.dias_traslado,
       CASE WHEN f.unidades_recibidas < f.unidades_trasladadas AND f.estado_movimiento <> 'En tránsito'
                 THEN 'Recibió menos unidades de las trasladadas'
            WHEN f.estado_movimiento = 'En tránsito'
                 THEN 'Sigue en tránsito'
            WHEN NOT f.tiene_costo THEN 'Traslado sin costo logístico registrado'
       END AS motivo
FROM dw.fact_traslado f
WHERE (f.unidades_recibidas < f.unidades_trasladadas AND f.estado_movimiento <> 'En tránsito')
   OR f.estado_movimiento = 'En tránsito' OR NOT f.tiene_costo;
-- Conciliación: costo logístico del encabezado (costo_logistico_bolivia) vs suma de costo_producto
CREATE OR REPLACE VIEW dw.vw_aud_costo_conciliacion AS
SELECT t.id_movimiento, t.costo_logistico_total_usd AS logistico_encabezado_usd,
       ROUND(SUM(c.unidades*(COALESCE(c.flete_terrestre_unit_usd,0)+COALESCE(c.arancel_unit_usd,0)+COALESCE(c.iva_unit_usd,0))),2) AS suma_detalle_usd,
       ROUND(t.costo_logistico_total_usd - SUM(c.unidades*(COALESCE(c.flete_terrestre_unit_usd,0)+COALESCE(c.arancel_unit_usd,0)+COALESCE(c.iva_unit_usd,0))),2) AS diferencia_usd,
       CASE WHEN ABS(t.costo_logistico_total_usd - SUM(c.unidades*(COALESCE(c.flete_terrestre_unit_usd,0)+COALESCE(c.arancel_unit_usd,0)+COALESCE(c.iva_unit_usd,0)))) > 0.05*COUNT(*)
            THEN 'DESCUADRE' ELSE 'OK' END AS estado
FROM dw.fact_traslado t
JOIN (SELECT fc.id_movimiento, fc.unidades, fc.flete_terrestre_unit_usd, fc.arancel_unit_usd, fc.iva_unit_usd
      FROM dw.fact_costo_producto fc) c ON c.id_movimiento = t.id_movimiento
WHERE t.tiene_costo GROUP BY t.id_movimiento, t.costo_logistico_total_usd;
-- Inventario
CREATE OR REPLACE VIEW dw.vw_aud_inventario_bloqueados AS
SELECT f.id_item, dp.nombre_producto, ds.nombre_sede AS sede, dv.nombre_proveedor AS proveedor,
       f.dias_en_inventario, 'Ítem Bloqueado (cuarentena) hace más de 30 días' AS motivo
FROM dw.fact_inventario_item f
JOIN dw.dim_estado_item de ON f.sk_estado_item=de.sk_estado_item
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
JOIN dw.dim_proveedor dv ON f.sk_proveedor=dv.sk_proveedor
WHERE de.nombre_estado='Bloqueado' AND f.dias_en_inventario > 30;
-- Estado del ítem vs registro de venta (consistencia OLTP reflejada en el DW)
CREATE OR REPLACE VIEW dw.vw_aud_inventario_vendido_inconsistente AS
SELECT f.id_item, de.nombre_estado AS estado_item,
       CASE WHEN de.nombre_estado='Vendido' AND f.sk_tiempo_venta=-1 THEN 'Ítem Vendido sin detalle_venta'
            WHEN de.nombre_estado<>'Vendido' AND f.sk_tiempo_venta<>-1 THEN 'Ítem con venta registrada pero estado distinto de Vendido'
       END AS motivo
FROM dw.fact_inventario_item f JOIN dw.dim_estado_item de ON f.sk_estado_item=de.sk_estado_item
WHERE (de.nombre_estado='Vendido' AND f.sk_tiempo_venta=-1)
   OR (de.nombre_estado<>'Vendido' AND f.sk_tiempo_venta<>-1);
CREATE OR REPLACE VIEW dw.vw_aud_inventario_stock_negativo AS
SELECT sede, nombre_producto, fecha, tipo_evento, documento, stock_acumulado,
       'Stock acumulado negativo en el kardex' AS motivo
FROM dw.vw_rpt_kardex WHERE stock_acumulado < 0;
-- Reservas
CREATE OR REPLACE VIEW dw.vw_aud_reservas_activas_vencidas AS
SELECT r.id_reserva, r.estado_reserva, r.fecha_reserva, r.fecha_vencimiento,
       'Reserva Activa con fecha de vencimiento pasada (falta ejecutar p_vencer_reservas)' AS motivo
FROM dw.bronce_reserva r
WHERE r.estado_reserva = 'Activa' AND r.fecha_vencimiento < CURRENT_TIMESTAMP;
