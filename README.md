# Credit Ledger

A local-first Flutter app for parties, products, bills, and ledger entries.

## Project structure

- `lib/core/` — shared database access, app theme, formatting, and constants.
- `lib/features/parties/` — customers, suppliers, and credit balances.
- `lib/features/products/` — inventory and customer-specific pricing.
- `lib/features/bills/` — purchase and order bills, lists, and PDF generation.
- `lib/features/ledger/` — credit, payment, and expense entries.

Feature folders are ready for their own data, domain, and presentation code as
the app grows.

## Parties dashboard

The home screen shows receivables and payables, filters the party list by
balance direction, and opens a chronological party ledger. Use **Add Customer /
Supplier** to create a party with its opening balance, or record incoming and
outgoing payments from the ledger detail screen.

## Products & inventory

The **Products** tab lists stock, units, SKUs, and default prices, highlighting
items at or below their reorder level. Add or edit products and set
customer-specific price overrides from each product's detail sheet.

## Bills and PDFs

The **Bills** tab creates purchase and order bills. Order bills are for
customers; purchase bills are for suppliers. Product prices start with the
selected party's custom price when available, otherwise the product default.
Changing a bill's unit price only affects that bill. Saving appends the bill,
items, stock changes, and any payment entries in one SQLite transaction. Order
bills can save even when stock becomes negative; the app displays a warning.

Each saved bill gets an A4 PDF in the app's documents directory. The PDF path is
stored with its bill, and the preview offers system sharing and printing.
Invoices currently use **Your Business Name** as a placeholder.

## Expenses

The **Expenses** tab records daily expenses such as rent, transport, packaging,
and utilities as general ledger entries. The list shows the most recent 100
entries.

## Local database

`AppDatabase` creates the SQLite schema and enables foreign keys. `LedgerRepository`
provides party/product setup, customer-specific price lookup, expense entries,
payment entries, party balances, expense history, and atomic purchase/order bill
saves. Saved bills, bill items, and their bill-linked ledger entries are
append-only through this repository; corrections should be recorded as new
entries rather than overwriting history.

Opening balances are signed: a positive value means the party owes the business,
and a negative value means the business owes the party. `PartyBalance` reports
receivable and payable balances separately. Order bills may reduce stock below
zero; `SavedBill.hasNegativeStock` signals that warning to the caller.

## Optional Supabase sync

Cloud sync is optional and manual from the **Sync** tab. The app continues to
use SQLite when credentials are absent or the network is unavailable. Sync
requires an authenticated Supabase owner; create that owner under **Supabase
Dashboard → Authentication → Users** before signing in from the app. Public
sign-up is not exposed by the app.

### Set up Supabase

1. Open **Supabase Dashboard → SQL Editor → New query**.
2. Open [`supabase/schema.sql`](./supabase/schema.sql), copy the complete file
   into the query editor, and run it. It creates the six tables, indexes,
   stock reconciliation triggers, and authenticated-owner-only RLS policies.
3. In **Project Settings → API**, copy the Project URL and the publishable
   (or legacy `anon`) key. Never put a `service_role`/secret key in this app.
4. From the project directory, run Flutter with these compile-time values:

   ```powershell
   flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY
   ```

   Replace both example values with your project's values. Use the same
   `--dart-define` flags when building a release. The `.env` files are
   git-ignored; this app reads the compile-time defines and does not bundle or
   read a `.env` file.
5. Open the **Sync** tab, sign in with the owner user you created in Supabase,
   then tap **Sync now**.

Sync uses an installation UUID alongside each local integer ID, so the same
owner can sync multiple installations without ID collisions. This local
database is permanently linked to the first owner used for a connected sync
attempt; signing in as a different owner is blocked to prevent cross-account
uploads.
Concurrent edits use local-pending-wins, then last-write-wins on the next sync.
Stock is recalculated from the shared bill items. PDF files remain local; their
device-specific paths are not uploaded. Sync errors are shown in the Sync tab
and pending local changes can be retried.

Run the automated checks with:

```powershell
flutter analyze
flutter test
```

The smoke workflow test uses a disposable in-memory SQLite database. It
verifies sample customer, product, pricing, bill, stock, balance, and PDF
behavior without adding demo records to the app's local database.

## Run

```sh
flutter pub get
flutter run
```

## Web preview

The Edge/web target uses SQLite compiled to WebAssembly with IndexedDB storage.
The generated `web/sqlite3.wasm` and `web/sqflite_sw.js` files are required.
Regenerate them after changing the web SQLite package version:

```powershell
dart run sqflite_common_ffi_web:setup
flutter run -d edge --web-port 53817
```

The browser preview supports local database navigation and editing. PDF file
saving and native share/print actions are intended for mobile and desktop.
