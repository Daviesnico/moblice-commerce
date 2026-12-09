-- 03_seed_sample.sql : sample categories and products for development.
-- Image URLs are free placeholder photos; replace them from the admin dashboard.
insert into public.categories(name, slug, description) values
 ('Phones & Tablets','phones-tablets','Smartphones, tablets and accessories'),
 ('Fashion','fashion','Clothing, shoes and bags'),
 ('Home & Kitchen','home-kitchen','Everyday home essentials'),
 ('Electronics','electronics','Audio, power and gadgets')
on conflict (slug) do nothing;

insert into public.products(category_id, name, description, price, image_url, stock_quantity, is_featured)
select c.id, p.name, p.description, p.price, 'https://picsum.photos/seed/' || p.seed || '/600/600', p.stock, p.featured
from (values
 ('phones-tablets','Android Smartphone 128GB','6.5-inch display, dual camera, long-lasting battery.',189.00,'phone1',25,true),
 ('phones-tablets','10-inch Tablet','Ideal for study and streaming, 64GB storage.',149.00,'tablet1',15,false),
 ('phones-tablets','Fast Charger 25W','USB-C fast charger with cable.',12.50,'charger1',100,false),
 ('fashion','Classic Cotton T-Shirt','Soft breathable cotton, available in several colours.',9.99,'tshirt1',80,true),
 ('fashion','Running Sneakers','Lightweight and comfortable everyday sneakers.',39.00,'shoes1',40,true),
 ('fashion','Canvas Backpack','Durable backpack with laptop compartment.',27.50,'bag1',35,false),
 ('home-kitchen','Non-stick Cooking Pot Set','Five-piece cookware set.',54.00,'pots1',20,false),
 ('home-kitchen','Electric Kettle 1.8L','Fast boil with auto shut-off.',19.00,'kettle1',50,true),
 ('home-kitchen','Table Fan','Quiet three-speed oscillating fan.',24.00,'fan1',30,false),
 ('electronics','Bluetooth Headphones','Wireless over-ear headphones with microphone.',34.00,'head1',45,true),
 ('electronics','20,000mAh Power Bank','Dual USB output, fast charging.',22.00,'power1',60,false),
 ('electronics','Smart LED Bulb (2 pack)','Energy-saving bulbs with warm and cool light.',8.00,'bulb1',120,false)
) as p(cat, name, description, price, seed, stock, featured)
join public.categories c on c.slug = p.cat
where not exists (select 1 from public.products x where x.name = p.name);

-- To make yourself an administrator, first register an account in the app
-- (or create it in Authentication > Users), then run (with your email):
-- update public.profiles set role = 'admin' where email = 'your-admin@email.com';
