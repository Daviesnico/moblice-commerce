-- =====================================================================
-- Mobile Commerce Marketplace | TECH307
-- 01_schema.sql : tables, constraints, indexes, triggers, functions,
--                 Row Level Security. Run in the Supabase SQL Editor.
-- NO card numbers or payment secrets are ever stored: the payments table
-- keeps only the provider name, the provider's reference id, the amount
-- and the status.
-- =====================================================================

-- ---------------------------------------------------------------- TABLES
create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   varchar(150) not null,
  email       varchar(255) not null unique,
  phone       varchar(30),
  address     text,
  city        varchar(100),
  country     varchar(100) not null default 'Sierra Leone',
  avatar_url  text,
  role        varchar(20) not null default 'customer' check (role in ('customer','admin')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.categories (
  id          uuid primary key default gen_random_uuid(),
  name        varchar(100) not null unique,
  slug        varchar(120) not null unique,
  description text,
  image_url   text,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.products (
  id               uuid primary key default gen_random_uuid(),
  category_id      uuid references public.categories(id) on delete set null,
  name             varchar(200) not null,
  description      text,
  price            numeric(12,2) not null check (price >= 0),
  currency         char(3) not null default 'USD',
  image_url        text,
  stock_quantity   integer not null default 0 check (stock_quantity >= 0),
  is_active        boolean not null default true,
  is_featured      boolean not null default false,
  popularity_count integer not null default 0 check (popularity_count >= 0),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create table public.carts (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null unique references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.cart_items (
  id         uuid primary key default gen_random_uuid(),
  cart_id    uuid not null references public.carts(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  quantity   integer not null check (quantity > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (cart_id, product_id)
);

create sequence public.order_number_seq start 1;

create table public.orders (
  id               uuid primary key default gen_random_uuid(),
  order_number     varchar(30) not null unique,
  user_id          uuid not null references public.profiles(id),
  status           varchar(20) not null default 'pending_payment'
                   check (status in ('pending_payment','paid','processing','shipped','delivered','cancelled')),
  subtotal         numeric(12,2) not null check (subtotal >= 0),
  shipping_fee     numeric(12,2) not null default 0 check (shipping_fee >= 0),
  total            numeric(12,2) not null check (total >= 0),
  currency         char(3) not null default 'USD',
  delivery_name    varchar(150) not null,
  delivery_phone   varchar(30)  not null,
  delivery_address text not null,
  delivery_city    varchar(100) not null,
  delivery_country varchar(100) not null,
  notes            text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create table public.order_items (
  id           uuid primary key default gen_random_uuid(),
  order_id     uuid not null references public.orders(id) on delete cascade,
  product_id   uuid references public.products(id) on delete set null,
  product_name varchar(200) not null,          -- snapshot at purchase time
  unit_price   numeric(12,2) not null check (unit_price >= 0),
  quantity     integer not null check (quantity > 0),
  line_total   numeric(12,2) not null check (line_total >= 0),
  created_at   timestamptz not null default now()
);

create table public.payments (
  id                  uuid primary key default gen_random_uuid(),
  order_id            uuid not null references public.orders(id) on delete cascade,
  user_id             uuid not null references public.profiles(id),
  provider            varchar(20) not null check (provider in ('stripe','paypal')),
  provider_payment_id varchar(255) unique,     -- e.g. Stripe PaymentIntent id (never card data)
  amount              numeric(12,2) not null check (amount >= 0),
  currency            char(3) not null default 'USD',
  status              varchar(20) not null default 'pending'
                      check (status in ('pending','succeeded','failed','refunded')),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

create table public.wishlists (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (user_id, product_id)
);

-- --------------------------------------------------------------- INDEXES
create index idx_products_category  on public.products(category_id);
create index idx_products_active    on public.products(is_active, is_featured, created_at desc);
create index idx_products_price     on public.products(price);
create index idx_products_name      on public.products(lower(name));
create index idx_cart_items_cart    on public.cart_items(cart_id);
create index idx_cart_items_product on public.cart_items(product_id);
create index idx_orders_user        on public.orders(user_id, created_at desc);
create index idx_orders_status      on public.orders(status);
create index idx_order_items_order  on public.order_items(order_id);
create index idx_order_items_prod   on public.order_items(product_id);
create index idx_payments_order     on public.payments(order_id);
create index idx_wishlists_user     on public.wishlists(user_id);

-- ------------------------------------------------------ HELPER FUNCTIONS
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

create or replace function public.owns_cart(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.carts where id = cid and user_id = auth.uid());
$$;

create or replace function public.owns_order(oid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.orders where id = oid and user_id = auth.uid());
$$;

-- ---------------------------------------------------------- TRIGGERS
-- keep updated_at current
create or replace function public.set_updated_at() returns trigger
language plpgsql as $$ begin new.updated_at := now(); return new; end $$;
do $$ declare t text; begin
  foreach t in array array['profiles','categories','products','carts','cart_items','orders','payments'] loop
    execute format('create trigger trg_%1$s_updated before update on public.%1$s for each row execute function public.set_updated_at()', t);
  end loop;
end $$;

-- create profile for every new auth user (always a customer)
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles(id, full_name, email, phone)
  values (new.id,
          coalesce(nullif(new.raw_user_meta_data->>'full_name',''), split_part(new.email,'@',1)),
          new.email,
          nullif(new.raw_user_meta_data->>'phone',''));
  return new;
end $$;
create trigger trg_on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- a customer can never change their own role or email
create or replace function public.guard_profile_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.is_admin() then
    if new.role <> old.role or new.email <> old.email or new.id <> old.id then
      raise exception 'Only an administrator can change role or email';
    end if;
  end if;
  return new;
end $$;
create trigger trg_guard_profile before update on public.profiles
  for each row execute function public.guard_profile_update();

-- cart quantity can never exceed available stock
create or replace function public.check_cart_item() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_stock int; v_active boolean;
begin
  select stock_quantity, is_active into v_stock, v_active from public.products where id = new.product_id;
  if v_active is distinct from true then raise exception 'This product is not available'; end if;
  if new.quantity > v_stock then
    raise exception 'Only % item(s) available', v_stock;
  end if;
  return new;
end $$;
create trigger trg_check_cart_item before insert or update on public.cart_items
  for each row execute function public.check_cart_item();

-- restore stock when an order is cancelled
create or replace function public.restore_stock_on_cancel() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'cancelled' and old.status <> 'cancelled' then
    update public.products p set stock_quantity = p.stock_quantity + oi.quantity
    from public.order_items oi where oi.order_id = new.id and oi.product_id = p.id;
  end if;
  return new;
end $$;
create trigger trg_restore_stock after update of status on public.orders
  for each row execute function public.restore_stock_on_cancel();

-- ------------------------------------------------- CUSTOMER FUNCTIONS
-- add (or increase) a product in the signed-in customer's cart
create or replace function public.add_to_cart(p_product uuid, p_qty integer default 1)
returns void language plpgsql security definer set search_path = public as $$
declare v_cart uuid;
begin
  if auth.uid() is null then raise exception 'Please sign in'; end if;
  if p_qty is null or p_qty < 1 then raise exception 'Quantity must be at least 1'; end if;
  insert into public.carts(user_id) values (auth.uid()) on conflict (user_id) do nothing;
  select id into v_cart from public.carts where user_id = auth.uid();
  insert into public.cart_items(cart_id, product_id, quantity) values (v_cart, p_product, p_qty)
  on conflict (cart_id, product_id) do update set quantity = public.cart_items.quantity + excluded.quantity;
end $$;

-- turn the cart into an order (status pending_payment). Stock is reserved here.
-- Shipping rule: free for subtotal >= 100, otherwise 5.00
create or replace function public.place_order(
  p_name text, p_phone text, p_address text, p_city text,
  p_country text default 'Sierra Leone', p_notes text default null,
  p_provider text default 'stripe')
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid(); v_cart uuid; v_order uuid;
  v_sub numeric(12,2) := 0; v_ship numeric(12,2); r record;
begin
  if v_uid is null then raise exception 'Please sign in'; end if;
  if coalesce(trim(p_name),'')='' or coalesce(trim(p_phone),'')='' or coalesce(trim(p_address),'')=''
     or coalesce(trim(p_city),'')='' then raise exception 'Delivery name, phone, address and city are required'; end if;
  if p_provider not in ('stripe','paypal') then raise exception 'Unsupported payment method'; end if;

  select id into v_cart from public.carts where user_id = v_uid;
  if v_cart is null or not exists (select 1 from public.cart_items where cart_id = v_cart) then
    raise exception 'Your cart is empty';
  end if;

  for r in select ci.quantity as qty, p.id as pid, p.name as pname, p.price as pprice,
                  p.stock_quantity as stock, p.is_active as active
           from public.cart_items ci join public.products p on p.id = ci.product_id
           where ci.cart_id = v_cart order by p.id for update of p
  loop
    if not r.active then raise exception '"%" is no longer available', r.pname; end if;
    if r.stock < r.qty then raise exception 'Only % of "%" left in stock', r.stock, r.pname; end if;
    v_sub := v_sub + r.pprice * r.qty;
  end loop;

  v_ship := case when v_sub >= 100 then 0 else 5 end;

  insert into public.orders(order_number, user_id, subtotal, shipping_fee, total,
         delivery_name, delivery_phone, delivery_address, delivery_city, delivery_country, notes)
  values ('MC-' || to_char(now(),'YYMMDD') || '-' || lpad(nextval('public.order_number_seq')::text, 5, '0'),
          v_uid, v_sub, v_ship, v_sub + v_ship,
          trim(p_name), trim(p_phone), trim(p_address), trim(p_city), coalesce(nullif(trim(p_country),''),'Sierra Leone'), p_notes)
  returning id into v_order;

  insert into public.order_items(order_id, product_id, product_name, unit_price, quantity, line_total)
  select v_order, p.id, p.name, p.price, ci.quantity, p.price * ci.quantity
  from public.cart_items ci join public.products p on p.id = ci.product_id where ci.cart_id = v_cart;

  update public.products p set stock_quantity = p.stock_quantity - ci.quantity,
                               popularity_count = p.popularity_count + ci.quantity
  from public.cart_items ci where ci.cart_id = v_cart and ci.product_id = p.id;

  insert into public.payments(order_id, user_id, provider, amount)
  values (v_order, v_uid, p_provider, v_sub + v_ship);

  delete from public.cart_items where cart_id = v_cart;
  return v_order;
end $$;

-- customer abandons an unpaid order: stock is returned automatically
create or replace function public.cancel_pending_order(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.orders set status = 'cancelled'
  where id = p_order and user_id = auth.uid() and status = 'pending_payment';
  if not found then raise exception 'Only your own unpaid orders can be cancelled'; end if;
  update public.payments set status = 'failed' where order_id = p_order and status = 'pending';
end $$;

-- --------------------------- BACKEND-ONLY FUNCTIONS (service role only)
-- Called by the secure backend AFTER it verified the payment with Stripe/PayPal.
create or replace function public.mark_order_paid(p_order uuid, p_provider_payment_id text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.payments set status = 'succeeded', provider_payment_id = p_provider_payment_id
  where order_id = p_order and status = 'pending';
  update public.orders set status = 'paid' where id = p_order and status = 'pending_payment';
end $$;

create or replace function public.mark_payment_failed(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.payments set status = 'failed' where order_id = p_order and status = 'pending';
  update public.orders set status = 'cancelled' where id = p_order and status = 'pending_payment';
end $$;

-- ------------------------------------------------ ADMIN REPORT FUNCTION
create or replace function public.admin_sales_summary() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'Not authorised'; end if;
  return jsonb_build_object(
    'total_customers', (select count(*) from profiles where role = 'customer'),
    'total_products',  (select count(*) from products),
    'total_orders',    (select count(*) from orders),
    'paid_orders',     (select count(*) from orders where status in ('paid','processing','shipped','delivered')),
    'total_revenue',   (select coalesce(sum(total),0) from orders where status in ('paid','processing','shipped','delivered')),
    'orders_by_status',(select coalesce(jsonb_object_agg(status, n),'{}'::jsonb) from (select status, count(*) n from orders group by status) s),
    'top_products',    (select coalesce(jsonb_agg(t),'[]'::jsonb) from (
                          select oi.product_name as name, sum(oi.quantity) as units
                          from order_items oi join orders o on o.id = oi.order_id
                          where o.status in ('paid','processing','shipped','delivered')
                          group by oi.product_name order by units desc limit 5) t));
end $$;

-- --------------------------------------------------------------- RLS
alter table public.profiles    enable row level security;
alter table public.categories  enable row level security;
alter table public.products    enable row level security;
alter table public.carts       enable row level security;
alter table public.cart_items  enable row level security;
alter table public.orders      enable row level security;
alter table public.order_items enable row level security;
alter table public.payments    enable row level security;
alter table public.wishlists   enable row level security;

-- profiles: own row or admin
create policy profiles_select on public.profiles for select to authenticated using (id = auth.uid() or public.is_admin());
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());

-- categories and products: everyone sees active ones; only admins write
create policy categories_select on public.categories for select to anon, authenticated using (is_active or public.is_admin());
create policy categories_write  on public.categories for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy products_select   on public.products   for select to anon, authenticated using (is_active or public.is_admin());
create policy products_write    on public.products    for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- carts and items: owner only
create policy carts_all on public.carts for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy cart_items_all on public.cart_items for all to authenticated
  using (public.owns_cart(cart_id)) with check (public.owns_cart(cart_id));

-- orders, items, payments: owner reads; admin reads; clients cannot insert (use place_order)
create policy orders_select on public.orders for select to authenticated using (user_id = auth.uid() or public.is_admin());
create policy orders_admin_update on public.orders for update to authenticated using (public.is_admin()) with check (public.is_admin());
create policy order_items_select on public.order_items for select to authenticated using (public.owns_order(order_id) or public.is_admin());
create policy payments_select on public.payments for select to authenticated using (user_id = auth.uid() or public.is_admin());

-- wishlists: owner only
create policy wishlists_all on public.wishlists for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ------------------------------------------------------------- GRANTS
revoke all on all tables in schema public from anon, authenticated;
grant select on public.categories, public.products to anon;
grant select, insert, update, delete on public.categories, public.products to authenticated;
grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.carts, public.cart_items, public.wishlists to authenticated;
grant select, update on public.orders to authenticated;
grant select on public.order_items, public.payments to authenticated;

-- lock down who can run the sensitive functions
revoke execute on function public.mark_order_paid(uuid, text), public.mark_payment_failed(uuid) from public, anon, authenticated;
grant  execute on function public.mark_order_paid(uuid, text), public.mark_payment_failed(uuid) to service_role;
revoke execute on function public.place_order(text,text,text,text,text,text,text),
                         public.add_to_cart(uuid,integer), public.cancel_pending_order(uuid),
                         public.admin_sales_summary() from public, anon;
grant  execute on function public.place_order(text,text,text,text,text,text,text),
                         public.add_to_cart(uuid,integer), public.cancel_pending_order(uuid),
                         public.admin_sales_summary() to authenticated;
