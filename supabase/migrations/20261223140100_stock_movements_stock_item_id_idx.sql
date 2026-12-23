create index concurrently if not exists stock_movements_stock_item_id_idx
    on public.stock_movements (stock_item_id);
