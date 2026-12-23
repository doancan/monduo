-- A member can correct an item on the shared list instead of deleting and typing it again.
-- Additive: earlier app versions never write these columns after insert.
grant update (name, quantity) on table public.shopping_items to authenticated;
