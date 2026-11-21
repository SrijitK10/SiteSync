Save this file in your repository root as `UPGRADE_IMPLEMENTATION_PLAN.md` alongside `PROJECT_OVERVIEW.md`, then feed it to Antigravity in **Planning Mode**. Every schema change, API endpoint, Flutter screen, and AI agent below is designed as a **strictly additive, backwards-compatible upgrade** to your existing **Flutter + NestJS 11 + MongoDB + Gemini** codebase so nothing currently in production breaks.

---

# SiteSync v2 — Non-Breaking Upgrade & AI Implementation Plan

## 1. Non-Breaking Engineering Guardrails (Mandatory Rules for Antigravity)

Before modifying any code in `app/` or `backend/`, enforce these compatibility contracts against the existing `SiteSync` system:

1. **Additive MongoDB Schemas Only:** Never rename, drop, or tighten validation on existing Mongoose fields in `User`, `Project`, `Flat`, `Milestone`, `Task`, `Attendance`, `MaterialRequest`, `Vendor`, `Contractor`, or `AssistantMessage`. All new fields must be optional with safe defaults (`default: ...`) so existing documents and older mobile APKs / Shorebird clients continue operating without deserialization crashes.


2. **Preserve Existing API Contracts:** Keep all existing NestJS routes, DTO response keys, JWT/Firebase Auth dual login flows, Azure Translation Interceptor (`Accept-Language`), and `KeepAliveService` (`/health`) untouched. Introduce new behaviors via optional query parameters, additive response properties, or new sub-routes.


3. **Preserve Existing Core UX Flows:** Do not remove or break the Kanban board, Infinite Visual Rollover Calendar (`TableCalendar`), Flat/Unit checklist copying (`FlatTasksScreen`), trade-specific attendance counters (`labourers_count`, `mistris_count`, `maati_kata_count`, `santras_count`), local `.xlsx` contractor export, OS Share Target (`ShareToTaskScreen`), Windows Desktop `NavigationRail` + `DesktopSectionShell`, Light/Dark theme, or 3-tier Font Scale (`100%/115%/130%`).


4. **RBAC Continuity:** Maintain the existing four-role hierarchy (`super_admin`, `admin`, `site_manager`, `viewer`) across all NestJS Guards and Flutter GoRouter guards—extending permissions rather than renaming roles.



---

## 2. Architecture Delta: What Stays vs. What Upgrades

| Layer | Existing Foundation (Keep Intact) | New Additive Upgrade (v2) |
| --- | --- | --- |
| **Mobile & Desktop Client (`app/`)** | Flutter 3.x, Riverpod v3.3+, GoRouter v17.1+, Dio v5.9+, `excel`, `receive_sharing_intent`, ARB (`en`, `hi`, `bn`), Shorebird

 | Add **`drift` (SQLite) Offline Sync Queue**, **`geolocator`** (GPS geofencing), **`record` + `flutter_tts**` (voice capture + audio read-aloud), client-side **photo watermarking & defect markup canvas**, and layman-first mobile views. |
| **Backend (`backend/`)** | NestJS 11, MongoDB + Mongoose v9.11+, Firebase Admin FCM, Cloudinary, Azure Translator, Gemini 2.0/1.5 Flash

 | Add **`@nestjs/schedule`** (cron jobs for nightly stock guard, 8 PM daily digest, weekly multi-tab Excel), **`exceljs` + `pdfkit**` (server-side company Excel & PO PDFs), and 4 new schemas in `materials/`. |
| **AI Layer (`assistant/`)** | Text/Banglish/Bengali NLP (`attendance` & `task` intents), Confirmation Cards, AI Milestone Generator, Subtask Decomposer, Supervision Feed

 | Upgrade to **Multimodal Audio Voice-to-Action** (multi-intent extraction incl. material usage), plus **3 new autonomous agents**: Vision OCR Invoice Matcher, Visual Progress Tagger, and Cross-Site Stock Arbitrage Guardian. |

---

## 3. UI/UX Upgrade Plan (Layman Field Usability + Multi-Project Control)

### 3.1 Field Ergonomics & Visual Tokens (Extending `app/lib/theme/app_theme.dart`)

Keep the existing `#16324F` Deep Navy / `#D79A45` Warm Amber brand identity, Dark Mode, Desktop Acrylic/Glass containers, and Font Scale presets, while adding field-usability enhancements for non-technical supervisors:

* **Project Identity Accent Strip:** Add a `projectAccentPalette` (`#1E3A8A`, `#0F766E`, `#B45309`, `#6D28D9`, `#BE123C`, `#15803D`) stored on each `Project`. Render an `8px` top color bar + site thumbnail on every mobile workspace screen so floating managers never mistake which site they are editing.
* **Thumb-Zone & Large Touch Targets:** Increase primary field action buttons (`AppButton` field variant), `+/-` quantity steppers, and camera/mic triggers to minimum `56px` height (and `64px` for the Center FAB).
* **Zero-Typing Input Widgets (`app/lib/widgets/`):**
* `VisualMaterialChipGrid`: Large icon cards (Cement, TMT Steel, Sand, Bricks, Tiles, Electrical, Plumbing) replacing manual text typing.
* `StepperCounterTile`: Big `-` / `+` buttons for stock quantities, usage, and labour headcounts.
* `AudioReadAloudButton`: Taps `flutter_tts` to read task titles, descriptions, and AI confirmation summaries aloud in the user's selected `en` / `hi` / `bn` locale.
* `SyncStatusPill`: Persistent header badge (`Green: Synced`, `Amber: N Queued Offline`, `Red: Tap to Retry`).



### 3.2 Multi-Project Role-Adaptive Navigation (`MainShellScreen` & GoRouter)

Keep the existing desktop `NavigationRail` and 4-destination `MainShellScreen` structure, but add smart role-based entry routing so multi-site complexity never overwhelms field workers:

| User Role & Site Count | Smart Landing Behavior | Multi-Project Switching UX |
| --- | --- | --- |
| **`site_manager` / `viewer` (1 assigned project)** | Auto-route directly into their assigned `ProjectDashboardScreen` (with a compact **"Today"** default view). | **Hide project switcher** on mobile (still accessible via settings/back if ever reassigned). Zero wrong-site errors. |
| **`site_manager` (2+ assigned projects)** | Land on active site selected by **GPS proximity** (`geolocator`). | Compact color-coded **Site Switcher Pill** in the AppBar + automatic **GPS Geofence Banner** (*"You are at Rupayan Aster — Switch workspace?"*) whenever physical coordinates enter a different project's radius. |
| **`super_admin` / `admin` (All projects)** | Land on upgraded **`DashboardScreen` (Portfolio Control Tower)**. | Health-sorted project cards + **Unified Cross-Site Approval Inbox** + **Master Milestone Calendar**; tap any card to drill into `ProjectDashboardScreen`. |

### 3.3 Upgraded Mobile Navigation & Global FAB (`QuickActionSheet`)

Upgrade the existing `QuickActionSheet` opened by the Global FAB into a **4-tile high-contrast radial/bottom sheet** designed for one-thumb site operation:

1. **🎙️ Speak Update (Voice AI):** Opens press-and-hold vernacular recorder (English / Bengali / Hindi / Banglish) directly into the upgraded AI confirmation card.
2. **📷 Snap Progress Photo:** Launches camera $\rightarrow$ stamps watermark $\rightarrow$ picks Project/Flat/Task & stage (`Before / During / After / Blocker`).
3. **🧾 Receive Material & Scan Bill:** Launches 2-Photo Gate Check (Invoice/Challan + Truck/Material) against open orders.
4. **📦 Request Material / 👷 Mark Crew:** Fast jump into visual material stepper or today's contractor attendance.

---

## 4. Screen-by-Screen Feature Upgrades (Mapping to Existing `app/lib/screens/`)

### 4.1 `dashboard_screen.dart` $\rightarrow$ Owner Portfolio Control Tower (Admin / Super Admin)

Upgrade the existing cross-project activity stream without removing the activity feed:

* **Section 1 — Health-Sorted Project Strip:** Horizontal/grid cards for all active projects sorted automatically by urgency score (overdue tasks + red stock + pending POs + open blockers float to #1). Shows Accent Color Bar, `% Complete`, Today's Total Crew, and Action Badges (`2 POs`, `1 Mismatch`, `1 Low Stock`).
* **Section 2 — Unified Cross-Site Approval Inbox:** Single chronological feed combining all pending `MaterialRequest` approvals, OCR Invoice Mismatches, and Escalated Task Blockers across *every* site—each tagged with its color-coded `[Project Pill]`. Supports 1-tap **`Approve & Send PO`**, **`Transfer from [Sibling Site]`** (when AI detects surplus), or **`Reject`**.
* **Section 3 — Master Milestone Calendar & Weekly Excel Button:** Cross-site calendar toggle surfacing major milestones (e.g., *dhalai* / slab pours) across all sites to prevent contractor collisions, plus a 1-tap **`Download Weekly Company Excel`** button.

### 4.2 `projects_screen.dart` $\rightarrow$ Template Creation & Safe Lifecycle

* **`+ Add Project` Blueprint Wizard:** Add optional **"Start from Blueprint"** (*G+4 Residential*, *Commercial Fit-Out*, or *Clone Structure from Existing Project*) to automatically clone standard `Milestone`, `Flat` patterns, and base `Task` templates in seconds.
* **GPS Geofence Pin Picker:** Optional map/current-location pin + radius (default `200m`) + Accent Color selector.
* **Safe Archiving & 2-Step PIN Delete:** Add `Archive Project` (moves to read-only `Archived` tab preserving GST bills & attendance records). Guard existing `Delete Project` behind a 2-step confirmation (type project name + 4-digit Admin PIN).

### 4.3 `project_dashboard_screen.dart` & `tasks_tab.dart` $\rightarrow$ Layman Layered Tasks & Photo Proof Space

* **Mobile-Friendly Layered Accordion View (Alongside Existing Kanban):** Add a view toggle (`Checklist Tree` | `Kanban` | `Calendar`) inside `TasksTab`. Default `site_manager` on mobile to the **Layered Accordion Tree** (`Milestone / Main Job` $\rightarrow$ expandable `Task` $\rightarrow$ `Subtasks`) so they never have to swipe horizontally across 3 Kanban columns on a phone; keep `Kanban` default on Desktop.


* **Dependency Lock & Progress Scrubber:** Inside each `Task`:
* Visual lock badge if `prerequisite_task_id` is incomplete (with supervisor override reason prompt).
* Thumb-friendly **Progress Slider (`0%–100%`)** or quantity stepper (`completed_qty / target_qty + unit`).


* **Dedicated Progress Photo Space (Inside Task Detail & `gallery_tab.dart`):**
* Structured **`Before` | `During` | `After` | `Blocker**` visual strip inside every Task & Flat view.
* **Client-Side Hard Watermarking:** Automatically burns `Project Name | Flat/Task | GPS Lat/Lng | Date & Time` into the image before upload. Soft warning + `off_site_logged: true` if outside geofence.
* **Configurable Daily Media Cap:** Enforces `project.daily_media_limit` (default `5` uploads/day per `site_manager` per site, editable by Admin; `0` = unlimited) with a clear progress pill (`3/5 uploaded today`).
* **Red-Circle Defect Markup & Voice Caption:** Lightweight painter overlay before upload + optional 10-second voice note.
* **Structured Blocker Escalation:** Upgrades existing `needs_follow_up` flag with blocker category (`material_shortage`, `labour`, `design`, `weather`) and instant Admin FCM alert.





### 4.4 `material_requests_screen.dart` $\rightarrow$ 3-Tab Material Hub (`Stock | Orders | Invoices`)

Transform the existing Requests + Vendors screen into a complete field-friendly material system without losing existing request history or vendor dialer cards:

* **Sub-Tab 1: `Stock (Have It)` (NEW):**
* Traffic-light visual cards for each material SKU at this site: **Green** (healthy), **Amber** (below `low_stock_threshold` — displays 1-tap `Reorder` button), **Red** (critical/empty).
* Two big buttons per card: **`- Used`** (logs daily consumption linked to a Task/Flat) and **`⇄ Transfer`** (initiates Inter-Site Transfer).


* **Sub-Tab 2: `Orders (Need It)` (UPGRADED):**
* Visual icon-card requisition form with `+/-` steppers & urgency chips (`Urgent`, `High`, `Medium`, `Low`).
* **One-Tap WhatsApp PO Sharing:** Once approved, generates a clean PDF Purchase Order via backend and opens `share_plus` straight to the vendor's WhatsApp.
* **Incoming Transfers Section:** Shows materials currently `in_transit` from sibling sites with a prominent green **`Confirm Receipt`** button.


* **Sub-Tab 3: `Invoices & Vendors (Got It)` (UPGRADED):**
* **Two-Photo Gate Check** when marking an order `Delivered` (or logging a `Direct Cash Purchase`):
1. **Mandatory:** Snap/upload Supplier GST Invoice or handwritten *challan*.
2. **Optional:** Snap unloaded material / truck plate.
3. Confirm `qty_received` and `qty_damaged` $\rightarrow$ **`SiteInventory` updates automatically** and triggers the Vision OCR Agent.


* **Invoice Vault:** Searchable gallery of all uploaded bills with AI Verification Badges (`✓ PO Matched`, `⚠ Rate/Qty Mismatch`, `⏳ Scanning`) and payment status (`Pending` / `Paid` / `Disputed`), plus existing Vendor Directory toggle.



### 4.5 `attendance_screen.dart` & `assistant_screen.dart`

* **`attendance_screen.dart`:** Keep exact existing trade fields (`labourers_count`, `mistris_count`, `maati_kata_count`, `santras_count`), contractor cards, and local Excel export. Add: (1) optional **Group Crew Photo** (geotagged), (2) **Offline Queue Support**, and (3) a quick **"Floating Worker Cross-Site Summary"** tab for Admins to inspect total days worked by a contractor across *all* sites without double-counting.


* **`assistant_screen.dart`:** Keep existing chat interface, Banglish/Bengali support, and Admin Supervision Feed. Add a large **Hold-to-Speak Microphone Button** with live waveform, **Multi-Action Confirmation Cards** (allowing a single voice note to confirm Task Progress + Attendance + Material Consumption simultaneously), and an **Audio Read-Aloud** button on every AI response.



---

## 5. Additive MongoDB / Mongoose Schema Extensions (`backend/src/`)

### 5.1 Additive Fields on Existing Collections (Zero Breaking Changes)

```typescript
// 1. projects/schemas/project.schema.ts (ADDITIVE)
accent_color: { type: String, default: '#1E3A8A' },
geofence_lat: { type: Number, required: false },
geofence_lng: { type: Number, required: false },
geofence_radius_m: { type: Number, default: 200 },
status: { type: String, enum: ['active', 'archived'], default: 'active' },
daily_media_limit: { type: Number, default: 5 }, // 0 = unlimited
blueprint_source: { type: String, required: false },

// 2. users/schemas/user.schema.ts (ADDITIVE)
admin_pin_hash: { type: String, required: false }, // For 2-step project delete
preferred_lang: { type: String, enum: ['en', 'hi', 'bn'], default: 'en' },

// 3. tasks/schemas/task.schema.ts (ADDITIVE)
prerequisite_task_id: { type: Types.ObjectId, ref: 'Task', required: false },
progress_pct: { type: Number, min: 0, max: 100, default: 0 },
target_qty: { type: Number, required: false },
completed_qty: { type: Number, default: 0 },
unit: { type: String, required: false },
blocker_category: { type: String, enum: ['material_shortage', 'labour', 'design', 'weather', 'other'], required: false },
client_sync_id: { type: String, unique: true, sparse: true },

// 4. tasks/schemas/task-attachment.schema.ts & projects/schemas/project-image.schema.ts (ADDITIVE)
stage: { type: String, enum: ['before', 'during', 'after', 'blocker', 'general'], default: 'general' },
voice_note_url: { type: String, required: false },
ai_tags: { type: [String], default: [] },
ai_quality_notes: { type: String, required: false },
gps_lat: { type: Number, required: false },
gps_lng: { type: Number, required: false },
off_site_logged: { type: Boolean, default: false },
client_sync_id: { type: String, unique: true, sparse: true },

// 5. materials/schemas/material-request.schema.ts (ADDITIVE)
material_sku_id: { type: Types.ObjectId, ref: 'MaterialCatalog', required: false },
expected_unit_rate: { type: Number, required: false },
qty_received: { type: Number, default: 0 },
qty_damaged: { type: Number, default: 0 },
po_number: { type: String, required: false },
po_pdf_url: { type: String, required: false },
arbitrage_suggestion: { type: Object, required: false }, // Populated by Stock Arbitrage Agent
client_sync_id: { type: String, unique: true, sparse: true },

// 6. attendance/schemas/attendance.schema.ts (ADDITIVE)
group_photo_url: { type: String, required: false },
gps_lat: { type: Number, required: false },
gps_lng: { type: Number, required: false },
off_site_logged: { type: Boolean, default: false },
client_sync_id: { type: String, unique: true, sparse: true },

```

### 5.2 Four New Collections in `backend/src/materials/schemas/`

1. **`MaterialCatalog` (Global Company SKUs):** `{ name, category, default_unit, icon_key, standard_rate_inr, is_active }` — pre-seeded with standard Indian construction items (*Cement Bags*, *TMT Steel 8mm/10mm/12mm/16mm*, *River Sand CFT*, *Stone Chips CFT*, *Red Bricks / AAC Blocks*, *Wall Putty*, *Tiles*, *PVC Conduit*).
2. **`SiteInventory` (Live Per-Site Stock):** `{ project_id, material_sku_id, current_qty, low_stock_threshold, updated_at }` — compound unique index on `(project_id, material_sku_id)`.
3. **`InventoryTransaction` (Immutable Ledger):** `{ project_id, material_sku_id, type: 'received' | 'consumed' | 'transfer_out' | 'transfer_in' | 'adjustment', qty_delta, linked_task_id?, linked_request_id?, linked_transfer_id?, logged_by, client_sync_id, created_at }`.
4. **`MaterialInvoice` (Challan / GST Invoice Vault):** `{ project_id, material_request_id?, vendor_id?, bill_image_url, delivery_photo_url?, uploaded_by, qty_received, qty_damaged, ocr_extracted: { vendor_name, invoice_no, gstin, line_items, unit_rate, total_amount }, ocr_status: 'pending' | 'verified' | 'mismatch_flagged' | 'manual', mismatch_note?, payment_status: 'pending' | 'paid' | 'disputed', received_at }`.
5. **`MaterialTransfer` (Inter-Site Stock Movement):** `{ from_project_id, to_project_id, material_sku_id, qty, challan_photo_url?, status: 'in_transit' | 'received' | 'cancelled', initiated_by, received_by?, created_at, received_at? }`.

---

## 6. AI Agent Suite Specification (Extending `backend/src/assistant/`)

Build all 5 agents inside the existing NestJS `AssistantModule` using your configured **Google Gemini 2.0 / 1.5 Flash** API client, logging all actions to `AssistantMessage` so they remain visible in the Admin **Supervision Feed**:

1. **Agent 1 — Multimodal Vernacular Voice-to-Action (Upgrades `POST /assistant/message` + adds `POST /assistant/voice`):**
* *Input:* Audio file (`.m4a`/`.aac` from Flutter `record`) or text in English, Bengali (বাংলা), Hindi (हिन्दी), or Banglish + active `projectId` context (Flats, active Tasks, Contractors, Material SKUs).
* *Behavior:* Single Gemini multimodal call transcribes and extracts **one or multiple actions** in strict JSON (`attendance`, `task_update`, `material_consumed`, `material_request`). Example: *"Rupayan Aster 3rd floor gathuni 60 percent done, 5 mistri 8 labour under Harkash, 25 bag cement used"* $\rightarrow$ returns one grouped Confirmation Card; tapping **Execute** commits all 3 records atomically.


2. **Agent 2 — Vision OCR Invoice & Challan Verifier (`POST /materials/invoices/:id/ocr` — Auto-triggered on upload):**
* *Input:* Uploaded GST invoice or handwritten paper *challan* image + linked `MaterialRequest` (`qty_ordered`, `expected_unit_rate`).
* *Behavior:* Extracts vendor, invoice number, GSTIN, quantities, unit rate, and grand total. Computes variance against PO; if rate variance $> 2\%$ or quantity mismatch exists, sets `ocr_status = 'mismatch_flagged'`, writes a plain-English `mismatch_note` (e.g., *"PO rate ₹380/bag vs Invoice ₹405/bag — ₹2,500 excess"*), and dispatches an instant Admin FCM alert into the Unified Approval Inbox.


3. **Agent 3 — Visual Progress & Quality Tagger (Async hook on `TaskAttachment` & `ProjectImage` upload):**
* *Input:* Watermarked site photo + Task/Flat title.
* *Behavior:* Classifies construction stage (`shuttering`, `rebar`, `dhalai`, `gathuni`, `plaster`, `putty`, `tiles`, `electrical`, `plumbing`), adds searchable `ai_tags`, and flags obvious safety or quality anomalies in `ai_quality_notes`.


4. **Agent 4 — Cross-Site Stock Arbitrage & 5-Day Shortage Guardian (Hook on PO create + Nightly `@Cron('0 21 * * *')`):**
* *On New Material Request:* Queries `SiteInventory` across all other `active` projects for the same `material_sku_id`. If a sibling site holds surplus stock above `2x low_stock_threshold` with no immediate consuming task in the next 7 days, populates `arbitrage_suggestion` on the request so the Owner's Unified Inbox shows a 1-tap **`Transfer from [Sibling Site] Instead`** button.
* *Nightly Guardian:* Scans tasks scheduled over the next 5 days against site stock levels and queues proactive shortage warnings for the morning digest.


5. **Agent 5 — Tiered FCM Router, 8:00 PM Daily AI Digest & Weekly Multi-Tab Excel Generator (`@nestjs/schedule`):**
* *Instant Push:* Blockers (`blocker_category` set), OCR invoice mismatches, critical red stock-outs, urgent PO requests.
* *Daily 8:00 PM IST Digest (`@Cron('0 20 * * *')`):* Gemini synthesizes all sites' daily logs (headcounts, completed tasks, photos uploaded, top 2 risks) into one crisp push notification + Dashboard summary card for `admin` and `super_admin`.
* *Weekly Multi-Tab Company Excel (`GET /reports/weekly-company-excel` + Sunday `@Cron('0 21 * * 0')`):* Built with `exceljs`—**Tab 1 (`Company Summary`)** aggregates spend, headcounts, progress %, and pending vendor dues across all sites; **Tabs 2..N (One Tab per Active Site)** detail task progress deltas, trade attendance totals, material stock ledgers (Opening / Received / Consumed / Transferred / Closing), and verified invoices.



---

## 7. Phased Execution Plan (For Antigravity)

Execute strictly one phase at a time. Run existing unit/build checks (`npm run build` in `backend/` and `flutter analyze` / `flutter test` in `app/`) at every gate to guarantee **zero regressions**.

### Phase 1: Safe Schema Extensions, Multi-Project Lifecycle & GPS Geofencing

* **Backend (`backend/`):** Apply additive fields to `Project`, `User`, `Task`, `TaskAttachment`, `ProjectImage`, `Attendance`, and `MaterialRequest`. Add `POST /projects/clone-template`, `PATCH /projects/:id/archive`, 2-step PIN verification on `DELETE /projects/:id`, and `GET /projects/health-summary` (risk-scored metrics for Control Tower).
* **Frontend (`app/`):** Implement `projectAccentPalette` header bar, role-adaptive GoRouter entry (1-site `site_manager` auto-lands in project; 2+ sites shows GPS switcher + geofence banner via `geolocator`), Blueprint project creation modal, and Archive/PIN-delete UI.
* **Verification Gate:** Existing login, project list, Kanban, and attendance endpoints return 100% backwards-compatible payloads; 1-site manager sees no project switcher; mock GPS coordinate shift triggers the site-switch banner; archiving hides a site from active lists while keeping it readable in the Archived tab.

### Phase 2: Offline-First Sync Engine (`drift`) & Layman Task / Photo Proof Space

* **Frontend (`app/`):** Integrate `drift` local SQLite queue + `SyncQueueService` wired into existing `Dio` interceptors + `SyncStatusPill`. Add **Layered Accordion Tree** view toggle to `TasksTab`, dependency lock indicator, progress slider/stepper, `AudioReadAloudButton` (`flutter_tts`), **Client-Side Photo Watermarking**, red-circle defect markup painter, `Before/During/After/Blocker` photo strip, and daily `daily_media_limit` cap enforcement (`3/5 uploaded today`).
* **Backend (`backend/`):** Add idempotent `client_sync_id` upsert handling across Task, Attachment, and Attendance write endpoints; enforce `daily_media_limit` server-side for `site_manager` role; add structured blocker escalation push notification.
* **Verification Gate:** Enable airplane mode on mobile emulator $\rightarrow$ log attendance, update task progress to 60%, upload 2 watermarked photos $\rightarrow$ verify `SyncStatusPill` shows queued count and blocks the 6th upload when limit = 5 $\rightarrow$ restore network $\rightarrow$ verify idempotent sync with zero duplicates and intact watermarks in MongoDB/Cloudinary.

### Phase 3: Full Materials Inventory, 2-Photo Gate Check, Invoice Vault & Inter-Site Transfers

* **Backend (`backend/`):** Add `MaterialCatalog` (with Indian construction seed script), `SiteInventory`, `InventoryTransaction`, `MaterialInvoice`, and `MaterialTransfer` in `MaterialsModule`. Implement atomic stock updates (Mongoose session/transactions) on Receive, Consume, Transfer Out (`in_transit`), and Confirm Receipt. Add server-side PO PDF generator (`pdfkit`).
* **Frontend (`app/`):** Upgrade `MaterialRequestsScreen` to the 3-tab hub (`Stock | Orders | Invoices & Vendors`) with `VisualMaterialChipGrid`, `StepperCounterTile`, Traffic-Light stock cards, `- Used` consumption modal, **2-Photo Gate Check** receiving flow, WhatsApp PO sharing (`share_plus`), and Inter-Site Transfer UI.
* **Verification Gate:** Run full end-to-end test: Request 100 Cement Bags $\rightarrow$ Approve & generate PO PDF $\rightarrow$ Receive 98 good + 2 damaged with challan photo $\rightarrow$ Verify Site A stock = 98 $\rightarrow$ Consume 20 on a Task $\rightarrow$ Transfer 30 to Site B $\rightarrow$ Confirm receipt at Site B $\rightarrow$ Assert Site A = 48, Site B = +30, and existing legacy `MaterialRequest` records still render cleanly.

### Phase 4: Owner Portfolio Control Tower & Unified Cross-Site Approvals

* **Backend (`backend/`):** Build `GET /dashboard/control-tower` (health-sorted project cards, unified cross-site approval inbox combining POs + OCR mismatches + open blockers, and master milestone calendar endpoint).
* **Frontend (`app/`):** Upgrade `DashboardScreen` (responsive for both Mobile and Windows Desktop `DesktopSectionShell` glass layout) with Health-Sorted Project Cards, Unified Color-Coded Approval Inbox (1-tap Approve / Transfer / Reject), and Cross-Site Master Milestone Calendar without breaking the existing Activity Stream.
* **Verification Gate:** Seed 3 projects (1 healthy, 1 with overdue task + low stock + pending PO, 1 archived). Verify the at-risk project sorts #1 automatically and an Admin can approve 3 requests across 2 sites from the Unified Inbox without switching screens.

### Phase 5: Multimodal AI Agent Suite (Voice, Invoice OCR, Visual Tagger & Stock Arbitrage)

* **Backend (`backend/`):** Upgrade `AssistantModule` with:
1. `POST /assistant/voice` (Multer audio $\rightarrow$ Gemini multimodal $\rightarrow$ multi-intent JSON supporting `attendance`, `task_update`, `material_consumed`, `material_request`).
2. Vision OCR worker on `MaterialInvoice` creation comparing extracted invoice totals/rates against linked `MaterialRequest` PO.
3. Async Vision Tagger populating `ai_tags` on uploaded progress photos.
4. Cross-Site Stock Arbitrage hook on PO creation + nightly 5-day shortage cron (`@nestjs/schedule`).


* **Frontend (`app/`):** Add Hold-to-Speak mic recorder (`record`) in `AssistantScreen` & `QuickActionSheet`, Multi-Action Confirmation Cards with TTS read-aloud, AI OCR verification badges (`✓ PO Matched` / `⚠ Rate Mismatch`) in the Invoice Vault, and `Transfer from [Site X]` banner in the Owner Inbox.
* **Verification Gate:** Send a mixed Banglish/Hindi/English audio/text sample (*"Rupayan Aster 3rd floor gathuni 50 percent done, 4 mistri 6 labour, 20 bag cement used"*) $\rightarrow$ verify 3 structured actions appear in one confirmation card and execute cleanly into MongoDB; upload a sample invoice with a 10% higher cement rate than the PO $\rightarrow$ verify `mismatch_flagged` status and Owner Inbox alert trigger automatically.

### Phase 6: Tiered Push Notifications & Automated Weekly Multi-Tab Company Excel

* **Backend (`backend/`):** Upgrade `NotificationsModule` with tiered routing (Instant Critical vs. 8:00 PM Daily AI Digest cron via Gemini). Add `ReportsModule` using `exceljs` to generate the multi-tab weekly company `.xlsx` workbook (`Company Summary` + per-site breakdown tabs) on-demand and via Sunday night cron.
* **Frontend (`app/`):** Add 1-tap **`Download Weekly Company Report`** button on `DashboardScreen` (with `share_plus` on mobile and native save dialog on Windows Desktop), plus notification preference toggles in `SettingsScreen`. Keep existing contractor-level local Excel export in `AttendanceScreen` untouched.
* **Verification Gate:** Trigger `GET /reports/weekly-company-excel` against multi-site seeded data; parse the generated `.xlsx` programmatically to verify Sheet 1 (`Company Summary`) totals equal the exact sum of individual site tabs across labour counts, material stock movements, and verified invoice spend; run full `flutter analyze` + `npm run build` regression sweep across Android, Web, and Windows Desktop targets.

---

## How to Kick Off Safely in Antigravity

Open your existing `SiteSync` repository in Antigravity, switch to **Planning Mode**, and paste this prompt:

```text
/plan Read both @PROJECT_OVERVIEW.md and @UPGRADE_IMPLEMENTATION_PLAN.md thoroughly. Inspect the existing NestJS modules in /backend/src and Flutter screens/providers in /app/lib before proposing any edits. Confirm our non-breaking compatibility strategy, flag any schema or GoRouter conflicts in the current codebase, and produce the exact file-by-file plan for Phase 1 only. Do not modify any files until I approve Phase 1.

```
