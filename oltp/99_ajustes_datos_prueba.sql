/* =====================================================================
   6. AJUSTES SUGERIDOS A LOS DATOS DE PRUEBA (ejecutar una sola vez)
   =====================================================================
   -- item.id_compra es obligatorio: los ítems de prueba se registran con su compra
   --   CALL p_registrar_item(<id_producto>, <id_sede>, <id_compra>, NULL);
   -- (el producto debe existir en detalle_compra de esa compra)
   -- Estados de movimiento según las reglas (En tránsito / Finalizado / Incompleto)
   update movimiento set estado = 'Finalizado' where estado in ('Completo', 'Completado');
   -- Si cargaste tasas como "USD por unidad" (script de demostración: CNY 0.1380, BOB 0.1449),
   -- conviértelas a "unidades por USD":
   -- update tipo_cambio_historico set tasa_respecto_usd = round(1 / tasa_respecto_usd, 4)
   --  where id_moneda in (select id_moneda from moneda where codigo_iso in ('CNY','BOB'))
   --    and tasa_respecto_usd < 1;
   ===================================================================== */
