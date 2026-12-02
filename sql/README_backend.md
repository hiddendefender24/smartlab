# Smart Lab Manager: Supabase backend (phase 2)

Status: written but NOT yet run against a database. Run it in a throwaway project first and work through the
checklist below before you put any patient data in it.

## 1. Set up
1. Create **two** Supabase projects: `smartlab-demo` (test data only) and `smartlab-prod`. Never mix them.
2. In each project open SQL Editor and run, in order: `001_schema.sql`, `002_security.sql`, `003_functions.sql`.
3. Authentication → Providers → Email: turn **off** "Allow new users to sign up" for production, then create each lab's
   first admin from the dashboard (Authentication → Users → Add user). With open signup, anyone could create a lab.
4. Log in as that user (app, or `supabase-js`) and call `rpc('create_lab', {p_lab_name, p_full_name})`.
   This creates the lab, makes the caller its admin, and adds Cash / bKash / Nagad / Bank accounts and expense categories.
5. Add staff: create the auth user (dashboard invite or the Edge Function below), then the admin calls
   `rpc('admin_set_staff', {p_user, p_name, p_role, p_designation})`.
   Roles: `admin, receptionist, lab_tech, verifier, signatory, accountant`.

## 2. Environment variables (frontend)
```
VITE_SUPABASE_URL=https://YOUR-PROJECT.supabase.co
VITE_SUPABASE_ANON_KEY=YOUR-ANON-KEY
```
Only the anon key goes in the frontend. Never put the `service_role` key in frontend code, in git, or in a `VITE_` variable.

## 3. How lab separation works
Every business table has `lab_id`. RLS only returns rows where `lab_id = current_lab()` (looked up from the logged-in
user's profile), so one lab can never read another's data, even by calling the API directly.
Money, tokens, workflow and results have no direct write policy: they change only through the RPCs
(`create_token, record_payment, record_refund, settle_commission, record_expense, record_income, save_result,
advance_item, amend_result`), which re-check permission, lab, amounts and idempotency keys inside one transaction.

## 4. Pass an idempotency key from the UI
Generate one UUID when the form opens and send it with every submit of that form. A double-click or retry then returns
the original record instead of creating a second token or payment.

## 5. Rules built in
- One token per visit, many tests; daily sequence `YYYYMMDD-001` from an atomic counter.
- Price and cost are copied onto the token item; later catalog changes do not alter old bills.
- Payment cannot exceed the outstanding balance; the bill row is locked, so two cashiers cannot over-collect.
- Commission is OFF per lab (`labs.commission_enabled = false`) until the admin verifies it is lawful for them.
  The rate is copied onto each commission entry. Accrual and payment are separate; paying a settlement is a ledger
  "out", never a second expense. Test-level overrides and fixed/percent, before/after discount are supported.
  Trigger options: at billing or at release. "On payment collected" is not implemented yet.
- Workflow moves one step at a time, with a permission per step. The verifier must differ from the data-entry user
  (`labs.separate_verifier`). The authorizer's name and designation come from their profile, not free text.
- Each release writes an immutable `report_versions` row. `amend_result` needs a reason, keeps every earlier version,
  and sends the report back through verify, authorize and release.
- `ledger_entries`, `report_versions` and `audit_logs` cannot be updated or deleted (trigger enforced).
- No reference intervals or interpretations are stored by the system. Templates hold whatever the lab enters.

## 6. Reports
`select * from cashbook('2026-10-22')` (opening + receipts - payments = closing per account),
`patient_dues`, `doctor_commission_balance`, `reconcile()` (should return zero rows).

## 7. Backup and restore
- Supabase Pro: daily backups, optionally Point-in-Time Recovery. Free plan has none, so use a dump:
  `pg_dump "$DATABASE_URL" -Fc -f smartlab-$(date +%F).dump` (run daily from a scheduled job, store off-site).
- Restore into a NEW project: `pg_restore --no-owner -d "$NEW_DATABASE_URL" smartlab-YYYY-MM-DD.dump`
  then check `reconcile()` and `cashbook(today)`. Test a restore once a month.

## 8. Edge Function to invite staff (uses the service key server-side only)
```ts
// supabase/functions/invite-staff/index.ts
import { createClient } from "npm:@supabase/supabase-js@2";
Deno.serve(async (req) => {
  const jwt = req.headers.get("Authorization")!.replace("Bearer ", "");
  const url = Deno.env.get("SUPABASE_URL")!;
  const asUser = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: `Bearer ${jwt}` } } });
  const { email, name, role, designation } = await req.json();
  const { data: ok } = await asUser.rpc("has_perm", { p: "user.manage" });
  if (!ok) return new Response("forbidden", { status: 403 });
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data, error } = await admin.auth.admin.inviteUserByEmail(email);
  if (error) return new Response(error.message, { status: 400 });
  const { error: e2 } = await asUser.rpc("admin_set_staff", { p_user: data.user.id, p_name: name, p_role: role, p_designation: designation });
  return new Response(e2 ? e2.message : "ok", { status: e2 ? 400 : 200 });
});
```

## 9. Test checklist (use the demo project; log in as each role)
- Two labs: user of lab A sees none of lab B's patients, tokens, payments (try direct table selects).
- Token with 3 tests, discount, partial payment: net, paid, due correct. Submit twice with the same key: one token.
- Overpay is rejected. Two simultaneous payments cannot exceed the due amount.
- Commission off: no entries. Turn on, set doctor rate: entries appear once; rate change does not alter old entries;
  settlement above outstanding is rejected; ledger shows "out" but expenses unchanged.
- Receptionist cannot read ledger or results; lab_tech cannot verify; same user cannot enter and verify.
- Release, amend, release again: two rows in `report_versions`, the first unchanged.
- Try `update ledger_entries ...` and `delete from audit_logs`: both fail.
- `reconcile()` returns zero rows; `cashbook()` closing matches a manual count.

## 10. Not done yet (next phases)
React frontend, Bangla/English switcher, PDF reports, CSV/Excel export, token cancellation, commission reversal on
refund, "commission on payment collected", demo seed data, monthly/annual report views.
