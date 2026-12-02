# Smart Lab Manager: setup

1. Create TWO Supabase projects: demo (test data) and prod. Try everything in demo first.
2. SQL Editor: run supabase/migrations/001 -> 002 -> 003 -> 004 -> 005 in order.
3. Authentication > Providers > Email: turn OFF "Allow new users to sign up" (prod). Create users from the dashboard.
4. Make yourself platform admin: see the last line of 005_platform.sql.
5. Copy .env.example to .env and fill VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY (Project Settings > API, anon key only).
6. npm install && npm run dev
7. Lab flow: lab admin logs in -> creates lab (status pending) -> platform admin approves in the Platform tab -> lab admin logs in again.
8. Deploy: npm run build -> upload dist/ (Vercel / Netlify / Firebase Hosting). Set the two VITE_ variables in the host dashboard.
Never put the service_role key in the frontend or in a VITE_ variable.
