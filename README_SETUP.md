# Mobile Commerce Marketplace – Setup (Stages 1–3)

1. Open the folder `mobile_commerce_marketplace` in PyCharm (File > Open).
2. Create the virtual environment: PyCharm > Settings > Project > Python Interpreter > Add Interpreter > Virtualenv (Python 3.10+).
3. In the PyCharm Terminal: `pip install -r requirements.txt`
4. Copy `.env.example` to `.env` and fill in SUPABASE_URL and SUPABASE_ANON_KEY
   (Supabase Dashboard > Project Settings > API). Leave the other keys empty for now.
5. Supabase Dashboard > SQL Editor > run, in order: `database/01_schema.sql`, `database/02_storage.sql`, `database/03_seed_sample.sql`.
6. Run `check_connection.py` (right-click > Run). Expect: Connected. Categories: 4 | Products: 12.
7. Run `main.py` to see the app window (desktop test). Android build comes in Stage 12.
8. Authentication > Providers > Email: for development you may switch OFF "Confirm email" so new accounts can log in immediately.
9. Make yourself admin after registering in the app (Stage 4): run in SQL Editor
   `update public.profiles set role = 'admin' where email = 'your-email';`
