-- DATA WAREHOUSE v2 - NÚCLEO COMPARTIDO + ESTRELLA 1 (VENTAS)
-- Esquema: dw        OLTP: public.* (misma instancia, SELECT directo)
-- Arquitectura: BRONCE (copia cruda) -> PLATA (limpio) -> ORO (dimensiones + hechos)
-- Moneda base: USD. La conversión a BOB se hace en las vistas (tasa histórica).
--
-- DECISIONES DE DISEÑO v2
--  * Dimensiones: UPSERT (llave sustituta estable, nunca se truncan, se comparten
--    entre estrellas). Esto elimina el error "cannot truncate a table referenced
--    in a foreign key constraint" de la v1.
--  * Hechos: TRUNCATE + INSERT (carga completa; ninguna tabla referencia a un hecho).
--  * BRONCE se genera a partir del OLTP (LIKE): si el modelo relacional recibe
--    nuevos atributos basta ejecutar CALL dw.p_regenerar_bronce().
--  * Miembro desconocido: sk = -1 en cada dimensión (nunca se pierde un hecho).
--
-- ORDEN DE EJECUCIÓN: A (este) -> C -> B -> D -> CALL dw.etl_todo();
-- Si migras desde la v1 ejecuta antes (borra todo el DW y lo reconstruye):
--   DROP SCHEMA IF EXISTS dw CASCADE;
-- ============================================================================
CREATE SCHEMA IF NOT EXISTS dw;
-- ============================================================================
-- 1. LOG Y CONTROL DE CALIDAD
-- ============================================================================
CREATE TABLE IF NOT EXISTS dw.log_etl (
  id_log SERIAL PRIMARY KEY,
  paso VARCHAR(100),
  estado VARCHAR(20),
  mensaje TEXT,
  registros_procesados INTEGER DEFAULT 0,
  fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS dw.errores_calidad (
  id_error SERIAL PRIMARY KEY,
  modulo VARCHAR(30),
  tabla_origen VARCHAR(80),
  id_registro VARCHAR(50),
  regla_incumplida VARCHAR(120),
  detalle TEXT,
  fecha_deteccion TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
-- ============================================================================
-- 2. CAPA BRONCE (copia tal cual del OLTP + fecha_carga)
--    Una tabla dw.bronce_<tabla> por cada tabla del OLTP que alimenta el DW.
-- ============================================================================
CREATE OR REPLACE PROCEDURE dw.p_crear_bronce(p_tabla TEXT, p_recrear BOOLEAN DEFAULT FALSE)
LANGUAGE plpgsql AS $$
BEGIN
  IF p_recrear THEN EXECUTE format('DROP TABLE IF EXISTS dw.bronce_%I', p_tabla); END IF;
  IF to_regclass('dw.bronce_'||p_tabla) IS NULL THEN
    EXECUTE format('CREATE TABLE dw.bronce_%I (LIKE public.%I)', p_tabla, p_tabla);
    EXECUTE format('ALTER TABLE dw.bronce_%I ADD COLUMN fecha_carga TIMESTAMP DEFAULT CURRENT_TIMESTAMP', p_tabla);
  END IF;
END; $$;
-- Recrea TODA la capa bronce (usar cuando el modelo relacional cambie: nuevos atributos / tablas)
CREATE OR REPLACE PROCEDURE dw.p_regenerar_bronce()
LANGUAGE plpgsql AS $$
DECLARE t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'moneda','tipo_cambio_historico','rol','sede','usuario','categoria','marca','producto',
    'cliente','proveedor','agente_logistico','estado_item','compra','detalle_compra','item',
    'movimiento','detalle_movimiento','costo_producto','costo_logistico_bolivia',
    'recepcion','recepcion_compra','recepcion_movimiento','detalle_recepcion',
    'venta','detalle_venta','reserva','detalle_reserva','precio_producto_sede',
    'reclamo','historial_reclamo']
  LOOP
    CALL dw.p_crear_bronce(t, TRUE);
  END LOOP;
  RAISE NOTICE 'Capa BRONCE regenerada desde el OLTP';
END; $$;
-- Copia cruda de una lista de tablas (TRUNCATE + INSERT ... SELECT *)
CREATE OR REPLACE PROCEDURE dw.p_copiar_bronce(p_tablas TEXT[])
LANGUAGE plpgsql AS $$
DECLARE t TEXT;
BEGIN
  FOREACH t IN ARRAY p_tablas LOOP
    CALL dw.p_crear_bronce(t);
    EXECUTE format('TRUNCATE dw.bronce_%I', t);
    EXECUTE format('INSERT INTO dw.bronce_%I SELECT * FROM public.%I', t, t);
  END LOOP;
END; $$;
CALL dw.p_regenerar_bronce();
-- ============================================================================
-- 3. CAPA PLATA DEL NÚCLEO (limpio y deduplicado)
-- ============================================================================
CREATE TABLE IF NOT EXISTS dw.plata_moneda (
  id_moneda INT PRIMARY KEY, codigo_iso VARCHAR(3) NOT NULL,
  nombre_moneda VARCHAR(50) NOT NULL, simbolo VARCHAR(5) NOT NULL, activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.plata_tipo_cambio (
  id_moneda INT, fecha DATE, tasa_respecto_usd DECIMAL(10,4) NOT NULL,
  PRIMARY KEY (id_moneda, fecha)
);
CREATE TABLE IF NOT EXISTS dw.plata_sede (
  id_sede INT PRIMARY KEY, nombre_sede VARCHAR(100) NOT NULL,
  tipo VARCHAR(30) NOT NULL, activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.plata_usuario (
  id_usuario INT PRIMARY KEY, nombre_completo VARCHAR(110) NOT NULL,
  rol VARCHAR(50) NOT NULL, sede_asignada VARCHAR(100) NOT NULL, activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.plata_producto (
  id_producto INT PRIMARY KEY, nombre_producto VARCHAR(100) NOT NULL,
  categoria VARCHAR(50) NOT NULL, marca VARCHAR(50) NOT NULL,
  margen_categoria_pct DECIMAL(5,4), gravamen_arancelario_pct DECIMAL(5,4),
  stock_minimo INT, activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.plata_cliente (
  id_cliente INT PRIMARY KEY, razon_social VARCHAR(150) NOT NULL,
  nit_ci VARCHAR(20) NOT NULL, activo BOOLEAN NOT NULL, fidelidad VARCHAR(50)
);
CREATE TABLE IF NOT EXISTS dw.plata_proveedor (
  id_proveedor INT PRIMARY KEY, nombre_proveedor VARCHAR(50) NOT NULL,
  confiabilidad VARCHAR(20), activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.plata_agente (
  id_agente INT PRIMARY KEY, nombre_agente VARCHAR(50) NOT NULL,
  confiabilidad VARCHAR(20), activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.plata_estado_item (
  id_estado INT PRIMARY KEY, nombre_estado VARCHAR(30) NOT NULL
);
-- Ítem físico con su trazabilidad y su costo.  Un ítem sabe de qué compra viene
-- (item.id_compra, nuevo en v6), por eso se conoce proveedor, fecha de compra e
-- ingreso al almacén. Costo: 1) landed del traslado que lo movió (costo_producto),
-- 2) si aún no fue costeado: costo puesto en almacén (precio + flete marítimo + honorario).
CREATE TABLE IF NOT EXISTS dw.plata_item (
  id_item VARCHAR(30) PRIMARY KEY,
  id_producto INT NOT NULL, id_estado INT NOT NULL, estado VARCHAR(30),
  id_sede INT NOT NULL, id_compra INT NOT NULL, id_proveedor INT, id_agente INT,
  fecha_compra DATE, fecha_ingreso DATE,
  costo_almacen_usd DECIMAL(10,4), costo_landed_usd DECIMAL(10,4),
  id_movimiento_costeo INT,
  costo_usd DECIMAL(10,4), origen_costo VARCHAR(20) NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.plata_venta_item (
  id_detalle_venta INT PRIMARY KEY, id_venta INT NOT NULL, nro_factura VARCHAR(30),
  id_item VARCHAR(30) NOT NULL, id_producto INT, id_cliente INT NOT NULL,
  id_usuario INT NOT NULL, id_sede INT NOT NULL, id_moneda INT NOT NULL,
  id_compra INT, id_proveedor INT, id_movimiento_costeo INT, origen_costo VARCHAR(20) NOT NULL,
  fecha_venta DATE NOT NULL, fecha_compra DATE, tasa_cambio DECIMAL(10,4) NOT NULL,
  precio_unitario_usd DECIMAL(10,2) NOT NULL,
  descuento_unitario_usd DECIMAL(10,2) NOT NULL DEFAULT 0.00,
  descuento_pct_cabecera DECIMAL(5,4) NOT NULL DEFAULT 0.0000,
  precio_neto_unitario_usd DECIMAL(10,2) NOT NULL,
  total_linea_usd DECIMAL(10,2) NOT NULL,
  monto_cabecera_usd DECIMAL(10,2) NOT NULL,
  costo_unitario_usd DECIMAL(10,4), utilidad_linea_usd DECIMAL(10,2), margen_pct DECIMAL(7,4)
);
-- ============================================================================
-- 4. CAPA ORO: DIMENSIONES CONFORMADAS (compartidas por todas las estrellas)
-- ============================================================================
-- 4.1 Tiempo (jerarquía: año > semestre > trimestre > mes > semana > día)
CREATE TABLE IF NOT EXISTS dw.dim_tiempo (
  sk_tiempo INT PRIMARY KEY,
  fecha DATE UNIQUE NOT NULL,
  anio INT NOT NULL, semestre INT NOT NULL, trimestre INT NOT NULL, mes INT NOT NULL,
  nombre_mes VARCHAR(15) NOT NULL, semana_iso INT NOT NULL, dia INT NOT NULL,
  nro_dia_semana INT NOT NULL, dia_semana VARCHAR(15) NOT NULL,
  es_fin_de_semana BOOLEAN NOT NULL,
  anio_semestre VARCHAR(8) NOT NULL, anio_trimestre VARCHAR(8) NOT NULL,
  anio_mes VARCHAR(7) NOT NULL
);
INSERT INTO dw.dim_tiempo VALUES
 (-1,'1900-01-01',1900,1,1,1,'Desconocido',1,1,1,'Desconocido',FALSE,'1900-S1','1900-T1','1900-01')
ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_tiempo
SELECT TO_CHAR(d,'YYYYMMDD')::INT, d::DATE,
  EXTRACT(YEAR FROM d)::INT,
  CASE WHEN EXTRACT(MONTH FROM d) <= 6 THEN 1 ELSE 2 END,
  EXTRACT(QUARTER FROM d)::INT,
  EXTRACT(MONTH FROM d)::INT,
  (ARRAY['Enero','Febrero','Marzo','Abril','Mayo','Junio','Julio','Agosto',
         'Septiembre','Octubre','Noviembre','Diciembre'])[EXTRACT(MONTH FROM d)::INT],
  EXTRACT(WEEK FROM d)::INT,
  EXTRACT(DAY FROM d)::INT,
  EXTRACT(ISODOW FROM d)::INT,
  (ARRAY['Lunes','Martes','Miércoles','Jueves','Viernes','Sábado','Domingo'])[EXTRACT(ISODOW FROM d)::INT],
  EXTRACT(ISODOW FROM d) >= 6,
  TO_CHAR(d,'YYYY') || '-S' || CASE WHEN EXTRACT(MONTH FROM d) <= 6 THEN 1 ELSE 2 END,
  TO_CHAR(d,'YYYY') || '-T' || EXTRACT(QUARTER FROM d)::INT,
  TO_CHAR(d,'YYYY-MM')
FROM generate_series('2020-01-01'::DATE,'2030-12-31'::DATE,'1 day'::INTERVAL) d
ON CONFLICT DO NOTHING;
-- 4.2 Dimensiones de negocio
CREATE TABLE IF NOT EXISTS dw.dim_producto (
  sk_producto SERIAL PRIMARY KEY, id_producto INT UNIQUE NOT NULL,
  nombre_producto VARCHAR(100) NOT NULL, categoria VARCHAR(50) NOT NULL,
  marca VARCHAR(50) NOT NULL, margen_categoria_pct DECIMAL(5,4),
  gravamen_arancelario_pct DECIMAL(5,4), stock_minimo INT, activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.dim_cliente (
  sk_cliente SERIAL PRIMARY KEY, id_cliente INT UNIQUE NOT NULL,
  razon_social VARCHAR(150) NOT NULL, nit_ci VARCHAR(20) NOT NULL,
  fidelidad VARCHAR(50), activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.dim_sede (
  sk_sede SERIAL PRIMARY KEY, id_sede INT UNIQUE NOT NULL,
  nombre_sede VARCHAR(100) NOT NULL, tipo VARCHAR(30) NOT NULL, activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.dim_usuario (
  sk_usuario SERIAL PRIMARY KEY, id_usuario INT UNIQUE NOT NULL,
  nombre_completo VARCHAR(110) NOT NULL, rol VARCHAR(50) NOT NULL,
  sede_asignada VARCHAR(100) NOT NULL, activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.dim_moneda (
  sk_moneda SERIAL PRIMARY KEY, id_moneda INT UNIQUE NOT NULL,
  codigo_iso VARCHAR(3) NOT NULL, nombre_moneda VARCHAR(50) NOT NULL,
  simbolo VARCHAR(5) NOT NULL, activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.dim_proveedor (
  sk_proveedor SERIAL PRIMARY KEY, id_proveedor INT UNIQUE NOT NULL,
  nombre_proveedor VARCHAR(50) NOT NULL, confiabilidad VARCHAR(20), activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.dim_agente (
  sk_agente SERIAL PRIMARY KEY, id_agente INT UNIQUE NOT NULL,
  nombre_agente VARCHAR(50) NOT NULL, confiabilidad VARCHAR(20), activo BOOLEAN NOT NULL
);
CREATE TABLE IF NOT EXISTS dw.dim_estado_item (
  sk_estado_item SERIAL PRIMARY KEY, id_estado INT UNIQUE NOT NULL,
  nombre_estado VARCHAR(30) NOT NULL
);
-- Miembros "Desconocido" (sk = -1)
INSERT INTO dw.dim_producto(sk_producto,id_producto,nombre_producto,categoria,marca,activo)
  VALUES (-1,-1,'Desconocido','Desconocido','Desconocido',FALSE) ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_cliente(sk_cliente,id_cliente,razon_social,nit_ci,fidelidad,activo)
  VALUES (-1,-1,'Desconocido','0','Desconocido',FALSE) ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_sede(sk_sede,id_sede,nombre_sede,tipo,activo)
  VALUES (-1,-1,'Desconocido','N/A',FALSE) ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_usuario(sk_usuario,id_usuario,nombre_completo,rol,sede_asignada,activo)
  VALUES (-1,-1,'Desconocido','N/A','N/A',FALSE) ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_moneda(sk_moneda,id_moneda,codigo_iso,nombre_moneda,simbolo,activo)
  VALUES (-1,-1,'XXX','Desconocida','?',FALSE) ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_proveedor(sk_proveedor,id_proveedor,nombre_proveedor,confiabilidad,activo)
  VALUES (-1,-1,'Desconocido',NULL,FALSE) ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_agente(sk_agente,id_agente,nombre_agente,confiabilidad,activo)
  VALUES (-1,-1,'Sin agente',NULL,FALSE) ON CONFLICT DO NOTHING;
INSERT INTO dw.dim_estado_item(sk_estado_item,id_estado,nombre_estado)
  VALUES (-1,-1,'Desconocido') ON CONFLICT DO NOTHING;
-- ============================================================================
-- 5. ETL DEL NÚCLEO: bronce -> plata -> dimensiones (upsert) -> plata_item
-- ============================================================================
CREATE OR REPLACE PROCEDURE dw.etl_cargar_nucleo()
LANGUAGE plpgsql AS $$
DECLARE v_registros INT := 0;
BEGIN
  RAISE NOTICE 'NÚCLEO: bronce';
  CALL dw.p_copiar_bronce(ARRAY[
    'moneda','tipo_cambio_historico','rol','sede','usuario','categoria','marca','producto',
    'cliente','proveedor','agente_logistico','estado_item','compra','detalle_compra','item',
    'movimiento','detalle_movimiento','costo_producto','costo_logistico_bolivia',
    'recepcion','recepcion_compra','recepcion_movimiento','detalle_recepcion']);
  RAISE NOTICE 'NÚCLEO: plata';
  TRUNCATE dw.plata_moneda, dw.plata_tipo_cambio, dw.plata_sede, dw.plata_usuario,
           dw.plata_producto, dw.plata_cliente, dw.plata_proveedor, dw.plata_agente,
           dw.plata_estado_item, dw.plata_item;
  INSERT INTO dw.plata_moneda
  SELECT DISTINCT ON (id_moneda) id_moneda, UPPER(TRIM(codigo_iso)), TRIM(nombre_moneda),
         TRIM(simbolo), COALESCE(activo,TRUE)
  FROM dw.bronce_moneda WHERE id_moneda IS NOT NULL ORDER BY id_moneda;
  INSERT INTO dw.plata_tipo_cambio
  SELECT DISTINCT ON (id_moneda, fecha) id_moneda, fecha, tasa_respecto_usd
  FROM dw.bronce_tipo_cambio_historico
  WHERE id_moneda IS NOT NULL AND fecha IS NOT NULL AND tasa_respecto_usd > 0
  ORDER BY id_moneda, fecha, fecha_carga DESC;
  INSERT INTO dw.plata_sede
  SELECT DISTINCT ON (id_sede) id_sede, INITCAP(TRIM(nombre_sede)), INITCAP(TRIM(tipo)),
         COALESCE(activo,TRUE)
  FROM dw.bronce_sede WHERE id_sede IS NOT NULL ORDER BY id_sede;
  INSERT INTO dw.plata_usuario
  SELECT DISTINCT ON (u.id_usuario) u.id_usuario,
         INITCAP(TRIM(u.nombre))||' '||INITCAP(TRIM(u.apellido)),
         COALESCE(INITCAP(TRIM(r.nombre_rol)),'Sin Rol'),
         COALESCE(INITCAP(TRIM(s.nombre_sede)),'Sin Sede'),
         COALESCE(u.activo,TRUE)
  FROM dw.bronce_usuario u
  LEFT JOIN dw.bronce_rol r ON u.id_rol=r.id_rol
  LEFT JOIN dw.bronce_sede s ON u.id_sede=s.id_sede
  WHERE u.id_usuario IS NOT NULL ORDER BY u.id_usuario;
  INSERT INTO dw.plata_producto
  SELECT DISTINCT ON (p.id_producto) p.id_producto, TRIM(p.nombre_producto),
         COALESCE(INITCAP(TRIM(c.nombre_categoria)),'Sin Categoría'),
         COALESCE(UPPER(TRIM(m.marca)),'SIN MARCA'),
         c.porcentaje_margen_ganancia, c.gravamen_arancelario,
         p.stock_minimo, COALESCE(p.activo,TRUE)
  FROM dw.bronce_producto p
  LEFT JOIN dw.bronce_categoria c ON p.id_categoria=c.id_categoria
  LEFT JOIN dw.bronce_marca m ON p.id_marca=m.id_marca
  WHERE p.id_producto IS NOT NULL ORDER BY p.id_producto;
  INSERT INTO dw.plata_cliente
  SELECT DISTINCT ON (id_cliente) id_cliente, TRIM(razon_social_o_nombre), TRIM(nit_ci),
         COALESCE(activo,TRUE), NULLIF(TRIM(fidelidad),'')
  FROM dw.bronce_cliente WHERE id_cliente IS NOT NULL ORDER BY id_cliente;
  INSERT INTO dw.plata_proveedor
  SELECT DISTINCT ON (id_proveedor) id_proveedor, TRIM(nombre_proveedor),
         COALESCE(confiabilidad,'normal'), COALESCE(activo,TRUE)
  FROM dw.bronce_proveedor WHERE id_proveedor IS NOT NULL ORDER BY id_proveedor;
  INSERT INTO dw.plata_agente
  SELECT DISTINCT ON (id_agente) id_agente, TRIM(nombre_agente),
         COALESCE(confiabilidad,'normal'), COALESCE(activo,TRUE)
  FROM dw.bronce_agente_logistico WHERE id_agente IS NOT NULL ORDER BY id_agente;
  INSERT INTO dw.plata_estado_item
  SELECT DISTINCT ON (id_estado) id_estado, INITCAP(TRIM(nombre_estado))
  FROM dw.bronce_estado_item WHERE id_estado IS NOT NULL ORDER BY id_estado;
  -- Ítem con trazabilidad y costo (ver comentario de la tabla)
  INSERT INTO dw.plata_item
  SELECT i.id_item, i.id_producto, i.id_estado, e.nombre_estado, i.id_sede, i.id_compra,
         c.id_proveedor, c.id_agente, c.fecha_compra, rcp.fecha_ingreso,
         ca.costo_almacen, lc.costo_landed, lc.id_movimiento,
         COALESCE(lc.costo_landed, ca.costo_almacen),
         CASE WHEN lc.costo_landed IS NOT NULL THEN 'Landed (traslado)'
              WHEN ca.costo_almacen IS NOT NULL THEN 'Costo en almacén'
              ELSE 'Sin costo' END
  FROM dw.bronce_item i
  LEFT JOIN dw.plata_estado_item e ON e.id_estado = i.id_estado
  LEFT JOIN dw.bronce_compra c ON c.id_compra = i.id_compra
  LEFT JOIN LATERAL (
      SELECT MIN(r.fecha_recepcion) AS fecha_ingreso
      FROM dw.bronce_recepcion_compra rc JOIN dw.bronce_recepcion r ON r.id_recepcion = rc.id_recepcion
      WHERE rc.id_compra = i.id_compra) rcp ON TRUE
  LEFT JOIN LATERAL (
      SELECT AVG(dc.precio_unitario_usd + COALESCE(dc.costo_flete_maritimo_unitario,0)
                 + COALESCE(dc.costo_flete_maritimo_honorario_unitario,0)) AS costo_almacen
      FROM dw.bronce_detalle_compra dc
      WHERE dc.id_compra = i.id_compra AND dc.id_producto = i.id_producto
        AND dc.precio_unitario_usd > 0) ca ON TRUE
  LEFT JOIN LATERAL (
      SELECT cp.costo_producto_final_usd AS costo_landed, cp.id_movimiento
      FROM dw.bronce_detalle_movimiento dm
      JOIN dw.bronce_costo_producto cp ON cp.id_movimiento = dm.id_movimiento AND cp.id_producto = i.id_producto
      JOIN dw.bronce_movimiento m ON m.id_movimiento = dm.id_movimiento
      WHERE dm.id_item = i.id_item
      ORDER BY m.fecha_hora DESC, cp.id_costo_producto DESC LIMIT 1) lc ON TRUE
  WHERE i.id_item IS NOT NULL;
  RAISE NOTICE 'NÚCLEO: dimensiones (upsert)';
  INSERT INTO dw.dim_moneda(id_moneda,codigo_iso,nombre_moneda,simbolo,activo)
  SELECT id_moneda,codigo_iso,nombre_moneda,simbolo,activo FROM dw.plata_moneda
  ON CONFLICT (id_moneda) DO UPDATE SET codigo_iso=EXCLUDED.codigo_iso,
    nombre_moneda=EXCLUDED.nombre_moneda, simbolo=EXCLUDED.simbolo, activo=EXCLUDED.activo;
  INSERT INTO dw.dim_sede(id_sede,nombre_sede,tipo,activo)
  SELECT id_sede,nombre_sede,tipo,activo FROM dw.plata_sede
  ON CONFLICT (id_sede) DO UPDATE SET nombre_sede=EXCLUDED.nombre_sede,
    tipo=EXCLUDED.tipo, activo=EXCLUDED.activo;
  INSERT INTO dw.dim_usuario(id_usuario,nombre_completo,rol,sede_asignada,activo)
  SELECT id_usuario,nombre_completo,rol,sede_asignada,activo FROM dw.plata_usuario
  ON CONFLICT (id_usuario) DO UPDATE SET nombre_completo=EXCLUDED.nombre_completo,
    rol=EXCLUDED.rol, sede_asignada=EXCLUDED.sede_asignada, activo=EXCLUDED.activo;
  INSERT INTO dw.dim_producto(id_producto,nombre_producto,categoria,marca,margen_categoria_pct,
                              gravamen_arancelario_pct,stock_minimo,activo)
  SELECT id_producto,nombre_producto,categoria,marca,margen_categoria_pct,
         gravamen_arancelario_pct,stock_minimo,activo FROM dw.plata_producto
  ON CONFLICT (id_producto) DO UPDATE SET nombre_producto=EXCLUDED.nombre_producto,
    categoria=EXCLUDED.categoria, marca=EXCLUDED.marca,
    margen_categoria_pct=EXCLUDED.margen_categoria_pct,
    gravamen_arancelario_pct=EXCLUDED.gravamen_arancelario_pct,
    stock_minimo=EXCLUDED.stock_minimo, activo=EXCLUDED.activo;
  INSERT INTO dw.dim_cliente(id_cliente,razon_social,nit_ci,fidelidad,activo)
  SELECT id_cliente,razon_social,nit_ci,fidelidad,activo FROM dw.plata_cliente
  ON CONFLICT (id_cliente) DO UPDATE SET razon_social=EXCLUDED.razon_social,
    nit_ci=EXCLUDED.nit_ci, fidelidad=EXCLUDED.fidelidad, activo=EXCLUDED.activo;
  INSERT INTO dw.dim_proveedor(id_proveedor,nombre_proveedor,confiabilidad,activo)
  SELECT id_proveedor,nombre_proveedor,confiabilidad,activo FROM dw.plata_proveedor
  ON CONFLICT (id_proveedor) DO UPDATE SET nombre_proveedor=EXCLUDED.nombre_proveedor,
    confiabilidad=EXCLUDED.confiabilidad, activo=EXCLUDED.activo;
  INSERT INTO dw.dim_agente(id_agente,nombre_agente,confiabilidad,activo)
  SELECT id_agente,nombre_agente,confiabilidad,activo FROM dw.plata_agente
  ON CONFLICT (id_agente) DO UPDATE SET nombre_agente=EXCLUDED.nombre_agente,
    confiabilidad=EXCLUDED.confiabilidad, activo=EXCLUDED.activo;
  INSERT INTO dw.dim_estado_item(id_estado,nombre_estado)
  SELECT id_estado,nombre_estado FROM dw.plata_estado_item
  ON CONFLICT (id_estado) DO UPDATE SET nombre_estado=EXCLUDED.nombre_estado;
  SELECT COUNT(*) INTO v_registros FROM dw.plata_item;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Núcleo','OK','Bronce, plata y dimensiones conformadas cargadas',v_registros);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Núcleo','ERROR',SQLERRM);
  RAISE;
END; $$;
-- ============================================================================
-- 6. ESTRELLA 1: VENTAS   (grano: 1 fila = 1 detalle_venta = 1 ítem físico vendido)
-- ============================================================================
CREATE TABLE IF NOT EXISTS dw.fact_ventas (
  sk_fact_venta BIGSERIAL PRIMARY KEY,
  sk_tiempo INT NOT NULL REFERENCES dw.dim_tiempo(sk_tiempo),
  sk_producto INT NOT NULL REFERENCES dw.dim_producto(sk_producto),
  sk_cliente INT NOT NULL REFERENCES dw.dim_cliente(sk_cliente),
  sk_sede INT NOT NULL REFERENCES dw.dim_sede(sk_sede),
  sk_vendedor INT NOT NULL REFERENCES dw.dim_usuario(sk_usuario),
  sk_moneda INT NOT NULL REFERENCES dw.dim_moneda(sk_moneda),
  sk_proveedor INT NOT NULL REFERENCES dw.dim_proveedor(sk_proveedor),   -- trazabilidad (item.id_compra)
  id_venta INT NOT NULL,
  id_detalle_venta INT UNIQUE NOT NULL,
  nro_factura VARCHAR(30),
  id_item VARCHAR(30) NOT NULL,
  id_compra INT,
  id_movimiento_costeo INT,
  origen_costo VARCHAR(20) NOT NULL,
  cantidad INT NOT NULL DEFAULT 1,
  tasa_cambio DECIMAL(10,4) NOT NULL,
  precio_unitario_usd DECIMAL(10,2) NOT NULL,
  descuento_unitario_usd DECIMAL(10,2) NOT NULL DEFAULT 0.00,
  descuento_pct_cabecera DECIMAL(5,4) NOT NULL DEFAULT 0.0000,
  precio_neto_unitario_usd DECIMAL(10,2) NOT NULL,
  total_linea_usd DECIMAL(10,2) NOT NULL,
  monto_cabecera_usd DECIMAL(10,2) NOT NULL,
  costo_unitario_usd DECIMAL(10,4),
  utilidad_linea_usd DECIMAL(10,2),
  margen_pct DECIMAL(7,4),
  dias_desde_compra INT
);
CREATE INDEX IF NOT EXISTS ix_fact_ventas_tiempo ON dw.fact_ventas(sk_tiempo);
CREATE INDEX IF NOT EXISTS ix_fact_ventas_producto ON dw.fact_ventas(sk_producto);
CREATE INDEX IF NOT EXISTS ix_fact_ventas_sede ON dw.fact_ventas(sk_sede);
CREATE INDEX IF NOT EXISTS ix_fact_ventas_cliente ON dw.fact_ventas(sk_cliente);
CREATE INDEX IF NOT EXISTS ix_fact_ventas_proveedor ON dw.fact_ventas(sk_proveedor);
CREATE INDEX IF NOT EXISTS ix_fact_ventas_venta ON dw.fact_ventas(id_venta);
-- ---------- ETL BRONCE ----------
CREATE OR REPLACE PROCEDURE dw.etl_cargar_bronce_ventas()
LANGUAGE plpgsql AS $$
DECLARE v_registros INT := 0;
BEGIN
  CALL dw.p_copiar_bronce(ARRAY['venta','detalle_venta']);
  SELECT COUNT(*) INTO v_registros FROM dw.bronce_detalle_venta;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Bronce Ventas','OK','Copia cruda completada',v_registros);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Bronce Ventas','ERROR',SQLERRM);
  RAISE;
END; $$;
-- ---------- ETL PLATA ----------
CREATE OR REPLACE PROCEDURE dw.etl_cargar_plata_ventas()
LANGUAGE plpgsql AS $$
DECLARE v_registros INT := 0;
BEGIN
  TRUNCATE dw.plata_venta_item;
  DELETE FROM dw.errores_calidad WHERE modulo='ventas';
  -- Grano: 1 fila = 1 detalle_venta. El descuento de cabecera ya viene repartido
  -- en descuento_unitario (fn_registrar_venta), por eso neto = precio - descuento_unitario.
  INSERT INTO dw.plata_venta_item (
    id_detalle_venta,id_venta,nro_factura,id_item,id_producto,id_cliente,id_usuario,id_sede,
    id_moneda,id_compra,id_proveedor,id_movimiento_costeo,origen_costo,fecha_venta,fecha_compra,
    tasa_cambio,precio_unitario_usd,descuento_unitario_usd,descuento_pct_cabecera,
    precio_neto_unitario_usd,total_linea_usd,monto_cabecera_usd,
    costo_unitario_usd,utilidad_linea_usd,margen_pct)
  SELECT
    dv.id_detalle_venta, v.id_venta, v.nro_factura, TRIM(dv.id_item), pi.id_producto,
    v.id_cliente, v.id_usuario, v.id_sede, v.id_moneda,
    pi.id_compra, pi.id_proveedor, pi.id_movimiento_costeo, COALESCE(pi.origen_costo,'Sin costo'),
    v.fecha_venta, pi.fecha_compra, v.tasa_cambio,
    dv.precio_unitario_venta_usd,
    COALESCE(dv.descuento_unitario,0.00),
    COALESCE(v.descuento,0.0000),
    ROUND(dv.precio_unitario_venta_usd - COALESCE(dv.descuento_unitario,0.00),2),
    ROUND(dv.precio_unitario_venta_usd - COALESCE(dv.descuento_unitario,0.00),2),
    v.monto_total_usd,
    pi.costo_usd,
    CASE WHEN pi.costo_usd IS NOT NULL
         THEN ROUND(dv.precio_unitario_venta_usd - COALESCE(dv.descuento_unitario,0.00) - pi.costo_usd,2) END,
    CASE WHEN pi.costo_usd IS NOT NULL
          AND (dv.precio_unitario_venta_usd - COALESCE(dv.descuento_unitario,0.00)) > 0
         THEN ROUND((dv.precio_unitario_venta_usd - COALESCE(dv.descuento_unitario,0.00) - pi.costo_usd)
                    / (dv.precio_unitario_venta_usd - COALESCE(dv.descuento_unitario,0.00)),4) END
  FROM dw.bronce_detalle_venta dv
  JOIN dw.bronce_venta v ON dv.id_venta = v.id_venta
  LEFT JOIN dw.plata_item pi ON pi.id_item = TRIM(dv.id_item)
  WHERE dv.id_detalle_venta IS NOT NULL AND v.id_venta IS NOT NULL;
  -- Calidad: reglas que se registran (el hecho se carga igual, con sk = -1 o NULL)
  INSERT INTO dw.errores_calidad(modulo,tabla_origen,id_registro,regla_incumplida,detalle)
  SELECT 'ventas','bronce_detalle_venta', dv.id_detalle_venta::TEXT, 'Ítem sin Producto',
         'id_item '||COALESCE(dv.id_item,'NULL')||' no encontrado en item'
  FROM dw.bronce_detalle_venta dv
  LEFT JOIN dw.plata_item pi ON pi.id_item = TRIM(dv.id_item)
  WHERE pi.id_item IS NULL;
  INSERT INTO dw.errores_calidad(modulo,tabla_origen,id_registro,regla_incumplida,detalle)
  SELECT 'ventas','bronce_venta', id_venta::TEXT, 'Fecha Fuera de Rango',
         'fecha_venta '||fecha_venta::TEXT||' fuera de 2020-2030'
  FROM dw.bronce_venta WHERE fecha_venta NOT BETWEEN '2020-01-01' AND '2030-12-31';
  INSERT INTO dw.errores_calidad(modulo,tabla_origen,id_registro,regla_incumplida,detalle)
  SELECT 'ventas','plata_venta_item', id_detalle_venta::TEXT, 'Costo Faltante',
         'Ítem '||id_item||' vendido sin costo registrado'
  FROM dw.plata_venta_item WHERE costo_unitario_usd IS NULL;
  SELECT COUNT(*) INTO v_registros FROM dw.plata_venta_item;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Plata Ventas','OK','Limpieza completada',v_registros);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Plata Ventas','ERROR',SQLERRM);
  RAISE;
END; $$;
-- ---------- ETL HECHOS ----------
CREATE OR REPLACE PROCEDURE dw.etl_cargar_hechos_ventas()
LANGUAGE plpgsql AS $$
DECLARE v_registros INT := 0;
BEGIN
  TRUNCATE dw.fact_ventas RESTART IDENTITY;
  INSERT INTO dw.fact_ventas (
    sk_tiempo,sk_producto,sk_cliente,sk_sede,sk_vendedor,sk_moneda,sk_proveedor,
    id_venta,id_detalle_venta,nro_factura,id_item,id_compra,id_movimiento_costeo,origen_costo,
    cantidad,tasa_cambio,precio_unitario_usd,descuento_unitario_usd,descuento_pct_cabecera,
    precio_neto_unitario_usd,total_linea_usd,monto_cabecera_usd,
    costo_unitario_usd,utilidad_linea_usd,margen_pct,dias_desde_compra)
  SELECT
    COALESCE(dt.sk_tiempo,-1), COALESCE(dp.sk_producto,-1), COALESCE(dc.sk_cliente,-1),
    COALESCE(ds.sk_sede,-1), COALESCE(du.sk_usuario,-1), COALESCE(dm.sk_moneda,-1),
    COALESCE(dpv.sk_proveedor,-1),
    pvi.id_venta, pvi.id_detalle_venta, pvi.nro_factura, pvi.id_item, pvi.id_compra,
    pvi.id_movimiento_costeo, pvi.origen_costo,
    1, pvi.tasa_cambio, pvi.precio_unitario_usd, pvi.descuento_unitario_usd,
    pvi.descuento_pct_cabecera, pvi.precio_neto_unitario_usd, pvi.total_linea_usd,
    pvi.monto_cabecera_usd, pvi.costo_unitario_usd, pvi.utilidad_linea_usd, pvi.margen_pct,
    (pvi.fecha_venta - pvi.fecha_compra)
  FROM dw.plata_venta_item pvi
  LEFT JOIN dw.dim_tiempo dt ON pvi.fecha_venta = dt.fecha
  LEFT JOIN dw.dim_producto dp ON pvi.id_producto = dp.id_producto
  LEFT JOIN dw.dim_cliente dc ON pvi.id_cliente = dc.id_cliente
  LEFT JOIN dw.dim_sede ds ON pvi.id_sede = ds.id_sede
  LEFT JOIN dw.dim_usuario du ON pvi.id_usuario = du.id_usuario
  LEFT JOIN dw.dim_moneda dm ON pvi.id_moneda = dm.id_moneda
  LEFT JOIN dw.dim_proveedor dpv ON pvi.id_proveedor = dpv.id_proveedor;
  SELECT COUNT(*) INTO v_registros FROM dw.fact_ventas;
  INSERT INTO dw.log_etl(paso,estado,mensaje,registros_procesados)
  VALUES ('Hechos Ventas','OK','fact_ventas cargado',v_registros);
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('Hechos Ventas','ERROR',SQLERRM);
  RAISE;
END; $$;
-- ---------- ORQUESTADOR DEL MÓDULO ----------
-- p_con_nucleo = TRUE (por defecto) recarga también las dimensiones conformadas.
-- El orquestador general dw.etl_todo() lo llama con FALSE porque ya cargó el núcleo una vez.
CREATE OR REPLACE PROCEDURE dw.etl_ventas_todo(p_con_nucleo BOOLEAN DEFAULT TRUE)
LANGUAGE plpgsql AS $$
DECLARE v_inicio TIMESTAMP := CLOCK_TIMESTAMP();
BEGIN
  IF p_con_nucleo THEN CALL dw.etl_cargar_nucleo(); END IF;
  CALL dw.etl_cargar_bronce_ventas();
  CALL dw.etl_cargar_plata_ventas();
  CALL dw.etl_cargar_hechos_ventas();
  INSERT INTO dw.log_etl(paso,estado,mensaje)
  VALUES ('ETL Ventas Completo','OK',
          'Pipeline en '||ROUND(EXTRACT(EPOCH FROM (CLOCK_TIMESTAMP()-v_inicio))::NUMERIC,2)::TEXT||' s');
EXCEPTION WHEN OTHERS THEN
  INSERT INTO dw.log_etl(paso,estado,mensaje) VALUES ('ETL Ventas Completo','ERROR',SQLERRM);
  RAISE;
END; $$;
-- ============================================================================
-- 7. VISTAS DE REPORTES DE VENTAS
--    (Regla v2: el margen se calcula PONDERADO = utilidad / ventas, no promedio de promedios)
-- ============================================================================
-- R1: Ventas por tienda
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_tienda AS
SELECT ds.nombre_sede AS tienda,
       COUNT(DISTINCT f.id_venta) AS facturas,
       SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(f.total_linea_usd)/NULLIF(SUM(f.cantidad),0),2) AS precio_prom_item_usd,
       ROUND(SUM(COALESCE(f.utilidad_linea_usd,0)),2) AS utilidad_usd,
       ROUND(100.0*SUM(COALESCE(f.utilidad_linea_usd,0))/NULLIF(SUM(f.total_linea_usd),0),2) AS margen_pct
FROM dw.fact_ventas f JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
GROUP BY ds.nombre_sede ORDER BY ventas_usd DESC;
-- R2: Productos por monto, unidades y utilidad
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_producto AS
SELECT dp.nombre_producto, dp.categoria, dp.marca,
       SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(COALESCE(f.utilidad_linea_usd,0)),2) AS utilidad_usd,
       ROUND(100.0*SUM(COALESCE(f.utilidad_linea_usd,0))/NULLIF(SUM(f.total_linea_usd),0),2) AS margen_pct
FROM dw.fact_ventas f JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
GROUP BY dp.nombre_producto, dp.categoria, dp.marca ORDER BY ventas_usd DESC;
-- R3: Clientes
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_cliente AS
SELECT dc.razon_social AS cliente, dc.nit_ci, COALESCE(dc.fidelidad,'Sin nivel') AS fidelidad,
       COUNT(DISTINCT f.id_venta) AS facturas, SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(f.total_linea_usd)/COUNT(DISTINCT f.id_venta),2) AS ticket_promedio_usd,
       MIN(dt.fecha) AS primera_compra, MAX(dt.fecha) AS ultima_compra
FROM dw.fact_ventas f
JOIN dw.dim_cliente dc ON f.sk_cliente=dc.sk_cliente
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
GROUP BY dc.razon_social, dc.nit_ci, dc.fidelidad ORDER BY ventas_usd DESC;
-- R4: Ranking de vendedores
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_vendedor AS
SELECT du.nombre_completo AS vendedor, du.rol, ds.nombre_sede AS sede,
       COUNT(DISTINCT f.id_venta) AS facturas, SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(COALESCE(f.utilidad_linea_usd,0)),2) AS utilidad_usd,
       RANK() OVER (ORDER BY SUM(f.total_linea_usd) DESC) AS ranking
FROM dw.fact_ventas f
JOIN dw.dim_usuario du ON f.sk_vendedor=du.sk_usuario
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
GROUP BY du.nombre_completo, du.rol, ds.nombre_sede ORDER BY ventas_usd DESC;
-- R5: Evolución mensual
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_mes AS
SELECT dt.anio, dt.mes, dt.nombre_mes, dt.anio_mes,
       COUNT(DISTINCT f.id_venta) AS facturas, SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(COALESCE(f.utilidad_linea_usd,0)),2) AS utilidad_usd,
       ROUND(100.0*SUM(COALESCE(f.utilidad_linea_usd,0))/NULLIF(SUM(f.total_linea_usd),0),2) AS margen_pct
FROM dw.fact_ventas f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
GROUP BY dt.anio, dt.mes, dt.nombre_mes, dt.anio_mes ORDER BY dt.anio, dt.mes;
-- R6: Margen real por producto (costo real del lote vs precio neto)
CREATE OR REPLACE VIEW dw.vw_rpt_margen_producto AS
SELECT dp.nombre_producto, dp.categoria, dp.margen_categoria_pct*100 AS margen_objetivo_pct,
       ROUND(AVG(f.costo_unitario_usd),2) AS costo_prom_usd,
       ROUND(AVG(f.precio_neto_unitario_usd),2) AS precio_prom_usd,
       ROUND(AVG(f.utilidad_linea_usd),2) AS utilidad_prom_usd,
       ROUND(100.0*SUM(f.utilidad_linea_usd)/NULLIF(SUM(f.total_linea_usd),0),2) AS margen_real_pct
FROM dw.fact_ventas f JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
WHERE f.costo_unitario_usd IS NOT NULL
GROUP BY dp.nombre_producto, dp.categoria, dp.margen_categoria_pct ORDER BY margen_real_pct ASC;
-- R7: Ventas en BOB (tasa histórica vigente a la fecha de la venta; NO hay moneda fija en el código)
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_tienda_bob AS
SELECT ds.nombre_sede AS tienda, dt.anio, dt.mes,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(f.total_linea_usd * tc.tasa),2) AS ventas_bob
FROM dw.fact_ventas f
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
LEFT JOIN LATERAL (
   SELECT t.tasa_respecto_usd AS tasa
   FROM dw.plata_tipo_cambio t JOIN dw.plata_moneda m ON m.id_moneda=t.id_moneda
   WHERE m.codigo_iso='BOB' AND t.fecha <= dt.fecha
   ORDER BY t.fecha DESC LIMIT 1) tc ON TRUE
GROUP BY ds.nombre_sede, dt.anio, dt.mes ORDER BY dt.anio, dt.mes, ventas_usd DESC;
-- R8: Ventas por AÑO y SEMESTRE con variación contra el semestre anterior y contra el mismo semestre del año anterior
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_semestre AS
WITH s AS (
  SELECT dt.anio, dt.semestre, dt.anio_semestre,
         COUNT(DISTINCT f.id_venta) AS facturas, SUM(f.cantidad) AS unidades,
         SUM(f.total_linea_usd) AS ventas, SUM(COALESCE(f.utilidad_linea_usd,0)) AS utilidad
  FROM dw.fact_ventas f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
  GROUP BY dt.anio, dt.semestre, dt.anio_semestre)
SELECT anio, semestre, anio_semestre, facturas, unidades,
       ROUND(ventas,2) AS ventas_usd, ROUND(utilidad,2) AS utilidad_usd,
       ROUND(100.0*utilidad/NULLIF(ventas,0),2) AS margen_pct,
       ROUND(100.0*(ventas/NULLIF(LAG(ventas) OVER (ORDER BY anio,semestre),0)-1),2) AS var_vs_semestre_anterior_pct,
       ROUND(100.0*(ventas/NULLIF(LAG(ventas) OVER (PARTITION BY semestre ORDER BY anio),0)-1),2) AS var_vs_mismo_semestre_anio_ant_pct
FROM s ORDER BY anio, semestre;
-- R9: Ventas por AÑO (resumen ejecutivo anual)
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_anio AS
WITH a AS (
  SELECT dt.anio, COUNT(DISTINCT f.id_venta) AS facturas, SUM(f.cantidad) AS unidades,
         COUNT(DISTINCT f.sk_cliente) AS clientes,
         SUM(f.total_linea_usd) AS ventas, SUM(COALESCE(f.utilidad_linea_usd,0)) AS utilidad,
         SUM(f.descuento_unitario_usd) AS descuentos
  FROM dw.fact_ventas f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo GROUP BY dt.anio)
SELECT anio, facturas, unidades, clientes, ROUND(ventas,2) AS ventas_usd,
       ROUND(utilidad,2) AS utilidad_usd, ROUND(100.0*utilidad/NULLIF(ventas,0),2) AS margen_pct,
       ROUND(ventas/NULLIF(facturas,0),2) AS ticket_promedio_usd, ROUND(descuentos,2) AS descuentos_usd,
       ROUND(100.0*(ventas/NULLIF(LAG(ventas) OVER (ORDER BY anio),0)-1),2) AS crecimiento_anual_pct
FROM a ORDER BY anio;
-- R10: Ventas por trimestre y categoría (matriz para barras apiladas en Power BI)
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_trimestre_categoria AS
SELECT dt.anio_trimestre, dp.categoria,
       SUM(f.cantidad) AS unidades, ROUND(SUM(f.total_linea_usd),2) AS ventas_usd,
       ROUND(SUM(COALESCE(f.utilidad_linea_usd,0)),2) AS utilidad_usd,
       ROUND(100.0*SUM(f.total_linea_usd)/SUM(SUM(f.total_linea_usd)) OVER (PARTITION BY dt.anio_trimestre),2) AS participacion_pct
FROM dw.fact_ventas f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
GROUP BY dt.anio_trimestre, dp.categoria ORDER BY dt.anio_trimestre, ventas_usd DESC;
-- R11: Ventas por día de la semana (comportamiento de compra)
CREATE OR REPLACE VIEW dw.vw_rpt_ventas_dia_semana AS
SELECT dt.nro_dia_semana, dt.dia_semana, ds.nombre_sede AS tienda,
       COUNT(DISTINCT f.id_venta) AS facturas, ROUND(SUM(f.total_linea_usd),2) AS ventas_usd
FROM dw.fact_ventas f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
GROUP BY dt.nro_dia_semana, dt.dia_semana, ds.nombre_sede ORDER BY dt.nro_dia_semana, ventas_usd DESC;
-- R12: Descuentos otorgados (10% socio preferencial / 5% volumen) y su costo
CREATE OR REPLACE VIEW dw.vw_rpt_descuentos AS
SELECT dt.anio_semestre, ds.nombre_sede AS tienda,
       CASE WHEN f.descuento_pct_cabecera = 0 THEN 'Sin descuento'
            WHEN f.descuento_pct_cabecera = 0.05 THEN 'Volumen (5%)'
            WHEN f.descuento_pct_cabecera = 0.10 THEN 'Socio preferencial (10%)'
            ELSE 'Otro' END AS tipo_descuento,
       COUNT(DISTINCT f.id_venta) AS facturas, SUM(f.cantidad) AS unidades,
       ROUND(SUM(f.total_linea_usd),2) AS ventas_usd, ROUND(SUM(f.descuento_unitario_usd),2) AS descuento_usd
FROM dw.fact_ventas f
JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
GROUP BY dt.anio_semestre, ds.nombre_sede, 3 ORDER BY dt.anio_semestre, ds.nombre_sede, 3;
-- ============================================================================
-- 8. VISTAS DE AUDITORÍA DE VENTAS
-- ============================================================================
-- A1: Cuadre cabecera vs líneas
CREATE OR REPLACE VIEW dw.vw_aud_ventas_cuadre AS
SELECT f.id_venta, MAX(f.nro_factura) AS nro_factura,
       MAX(f.monto_cabecera_usd) AS monto_cabecera_usd,
       ROUND(SUM(f.total_linea_usd),2) AS suma_lineas_usd,
       ROUND(MAX(f.monto_cabecera_usd)-SUM(f.total_linea_usd),2) AS diferencia_usd,
       CASE WHEN ABS(MAX(f.monto_cabecera_usd)-SUM(f.total_linea_usd))>0.01
            THEN 'DESCUADRE' ELSE 'OK' END AS estado
FROM dw.fact_ventas f GROUP BY f.id_venta;
-- A2: Ítems vendidos sin costo o con costo estimado (afectan la utilidad)
CREATE OR REPLACE VIEW dw.vw_aud_ventas_sin_costo AS
SELECT f.id_venta, f.id_detalle_venta, f.id_item, dp.nombre_producto, f.precio_neto_unitario_usd,
       f.origen_costo,
       CASE WHEN f.costo_unitario_usd IS NULL THEN 'Sin costo registrado'
            ELSE 'Costo estimado (aún sin costeo de traslado)' END AS motivo
FROM dw.fact_ventas f LEFT JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
WHERE f.origen_costo <> 'Landed (traslado)';
-- A3: Fechas fuera de rango (desde Plata para conservar la fecha original)
CREATE OR REPLACE VIEW dw.vw_aud_ventas_fecha_invalida AS
SELECT id_venta, id_detalle_venta, fecha_venta,
       'Fecha fuera de rango dim_tiempo (2020-2030)' AS motivo
FROM dw.plata_venta_item WHERE fecha_venta NOT BETWEEN '2020-01-01' AND '2030-12-31';
-- A4: Descuento mayor o igual al precio
CREATE OR REPLACE VIEW dw.vw_aud_ventas_descuento_invalido AS
SELECT id_venta, id_detalle_venta, id_item, precio_unitario_usd, descuento_unitario_usd,
       'Descuento unitario mayor o igual al precio' AS motivo
FROM dw.plata_venta_item WHERE descuento_unitario_usd >= precio_unitario_usd;
-- A5: Ventas con pérdida (precio neto menor al costo real)
CREATE OR REPLACE VIEW dw.vw_aud_ventas_bajo_costo AS
SELECT f.id_venta, f.id_item, dp.nombre_producto, ds.nombre_sede AS tienda,
       f.precio_neto_unitario_usd, f.costo_unitario_usd, f.utilidad_linea_usd,
       'Se vendió por debajo del costo' AS motivo
FROM dw.fact_ventas f
JOIN dw.dim_producto dp ON f.sk_producto=dp.sk_producto
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
WHERE f.utilidad_linea_usd < 0;
-- A6: Vendedor registrando ventas en una sede que no es la suya
CREATE OR REPLACE VIEW dw.vw_aud_ventas_vendedor_otra_sede AS
SELECT DISTINCT f.id_venta, du.nombre_completo AS vendedor, du.sede_asignada, ds.nombre_sede AS sede_venta,
       'Vendedor de otra sede' AS motivo
FROM dw.fact_ventas f
JOIN dw.dim_usuario du ON f.sk_vendedor=du.sk_usuario
JOIN dw.dim_sede ds ON f.sk_sede=ds.sk_sede
WHERE du.sede_asignada NOT IN ('Sin Sede') AND du.sede_asignada <> ds.nombre_sede
  AND f.sk_vendedor<>-1 AND f.sk_sede<>-1;
-- A7: Meses sin tipo de cambio BOB (la vista R7 daría NULL)
CREATE OR REPLACE VIEW dw.vw_aud_ventas_sin_tasa_bob AS
SELECT DISTINCT dt.anio_mes, 'No existe tipo de cambio BOB vigente a esa fecha' AS motivo
FROM dw.fact_ventas f JOIN dw.dim_tiempo dt ON f.sk_tiempo=dt.sk_tiempo
WHERE NOT EXISTS (SELECT 1 FROM dw.plata_tipo_cambio t JOIN dw.plata_moneda m ON m.id_moneda=t.id_moneda
                  WHERE m.codigo_iso='BOB' AND t.fecha <= dt.fecha);
