# SiteSync — Project Architecture, Tech Stack & Feature Specification

> **SiteSync** (internally referred to as **Rupayan / SiteSync**) is an enterprise multi-platform construction management system engineered to streamline daily on-site reporting, labour attendance, task workflows, material procurement, and executive oversight across active construction projects.

---

## 1. Executive Summary

Construction sites operate in high-friction environments characterized by non-technical field workers, multilingual workforces, fragmented communications (e.g., WhatsApp groups, paper logs), and intermittent connectivity. 

**SiteSync** solves these challenges by providing:
- **Intuitive Multi-Platform Applications:** Tailored client experiences across **Android, iOS, Windows Desktop, macOS, and Web**, optimized for non-technical field supervisors as well as corporate desktop administrators.
- **Multilingual AI Site Assistant:** An agentic AI assistant powered by **Google Gemini 2.0 / 1.5 Flash** that understands colloquial English, Bengali script (বাংলা), and Romanized Bengali ("Banglish"), automatically transforming casual voice/text site messages into structured tasks and labour attendance logs.
- **Hierarchical Job-Site Organization:** Breakdown of construction sites into **Projects &rarr; Flats / Units / Common Areas &rarr; Milestones &rarr; Tasks &rarr; Subtasks**.
- **Specialized Workforce & Material Tracking:** Built-in attendance registers categorized by specialized Indian/South Asian site trades (Mistri, Labour, Santras/Carpenters, Maati-kata/Excavation) with one-click Excel reporting, paired with complete material requisition workflows.

---

## 2. High-Level System Architecture

The following diagram illustrates the end-to-end architecture across client platforms, backend services, third-party integrations, and data persistence layers:

```mermaid
flowchart TD
    subgraph Clients["Multi-Platform Client Tier (Flutter)"]
        AndroidApp["Android App (APK / Play Store)"]
        iOSApp["iOS App (IPA / TestFlight)"]
        WindowsApp["Windows Desktop (Win32 / MSIX / Bat)"]
        WebApp["Web App (Responsive Flutter Web)"]
        ShareTarget["OS Share Extension (Share-to-Task)"]
    end

    subgraph Gateway["API & Communication Layer"]
        DioClient["Dio HTTP Client (JWT, Locale, KeepAlive)"]
        FCM["Firebase Cloud Messaging (FCM Push)"]
    end

    subgraph Backend["Backend Tier (NestJS 11 + TypeScript)"]
        MainApp["NestJS Application Gateway"]
        AuthMod["AuthModule (JWT & Firebase Auth)"]
        UserMod["UsersModule & RBAC Guards"]
        ProjMod["ProjectsModule & Flat Seeding"]
        TaskMod["TasksModule & Attachments Engine"]
        MilestoneMod["MilestonesModule & AI Generator"]
        MatMod["MaterialsModule & Vendor Management"]
        AttendMod["AttendanceModule & Excel Engine"]
        TransMod["TranslationModule (Azure Interceptor)"]
        AssistantMod["AssistantModule (Gemini AI Agent)"]
    end

    subgraph External["External Cloud & AI Services"]
        Gemini["Google Gemini 2.0 / 1.5 Flash (NLP)"]
        AzureTrans["Azure Cognitive Services (Translator)"]
        Cloudinary["Cloudinary (CDN & Media Storage)"]
        FirebaseAdmin["Firebase Admin SDK (Auth & FCM)"]
        Shorebird["Shorebird CodePush (OTA Patches)"]
    end

    subgraph Persistence["Data & Storage Tier"]
        MongoDB[(MongoDB Atlas / Document DB)]
        MemoryCache[(NestJS Cache Manager)]
        BlobStorage[(GridFS / Buffer Attachments)]
    end

    Clients --> DioClient
    ShareTarget --> DioClient
    DioClient --> MainApp
    FCM -.-> AndroidApp
    FCM -.-> iOSApp

    MainApp --> AuthMod
    MainApp --> UserMod
    MainApp --> ProjMod
    MainApp --> TaskMod
    MainApp --> MilestoneMod
    MainApp --> MatMod
    MainApp --> AttendMod
    MainApp --> TransMod
    MainApp --> AssistantMod

    AuthMod --> FirebaseAdmin
    AssistantMod --> Gemini
    TransMod --> AzureTrans
    TaskMod --> Cloudinary
    ProjMod --> Cloudinary
    MatMod --> Cloudinary
    AndroidApp -.-> Shorebird

    Backend --> MongoDB
    Backend --> MemoryCache
    Backend --> BlobStorage
```

---

## 3. Technology Stack

### 3.1 Frontend (Cross-Platform Mobile, Desktop & Web)

| Component | Technology | Description |
|---|---|---|
| **Framework** | **Flutter 3.x (Dart 3.11+)** | Unified codebase targeting Android, iOS, Windows, macOS, Linux, and Web |
| **State Management** | **Flutter Riverpod (v3.3+)** | Compile-safe, reactive state providers, unread counters, and auth notifiers |
| **Routing** | **GoRouter (v17.1+)** | Declarative routing with deep linking, shell layouts, and auth/role guards |
| **HTTP Client** | **Dio (v5.9+)** | Interceptor pipeline managing JWT auth headers, dynamic `Accept-Language`, and base URL fallback |
| **Push Notifications**| **Firebase Messaging & Local Notifications** | Background and foreground field notifications with custom payload routing |
| **Authentication** | **Firebase Auth & Secure Storage** | SMS OTP authentication on mobile; email/password on iOS/Desktop; secure token caching |
| **Media & Uploads** | **Cloudinary Public SDK & Image Picker** | Direct-to-cloud visual inspection uploads, image compression, receipt attachments |
| **Desktop Shell** | **Custom Win32 / Glass UI** | Responsive `NavigationRail`, Windows backdrop gradients, desktop metric dashboards |
| **Reporting / Export** | **Excel (`excel: ^4.0.6`) & Share Plus** | Local generation and native sharing of `.xlsx` contractor labour summaries |
| **Native Integration** | **Receive Sharing Intent** | OS-level share target allowing site managers to share photos/PDFs straight from WhatsApp/Camera into tasks |
| **OTA Updates** | **Shorebird CodePush** | Seamless over-the-air binary updates bypassing standard app store review delays |
| **Localization** | **Flutter Localizations & ARB** | Tri-lingual interface supporting English (`en`), Hindi (`hi`), and Bengali (`bn`) |

---

### 3.2 Backend (Enterprise API & Services)

| Component | Technology | Description |
|---|---|---|
| **Runtime & Framework**| **Node.js (v22+) & NestJS 11** | Modular, enterprise TypeScript backend adhering to Clean Architecture principles |
| **Database & ODM** | **MongoDB & Mongoose (v9.11+)** | High-performance document database; flexible schemas for tasks, subtasks, notes, and attendance |
| **Security & Auth** | **Passport-JWT & Bcrypt** | Dual authentication strategy: Firebase ID token verification + bcrypt-hashed JWT sessions |
| **AI Processing** | **Google Gemini 2.0 / 1.5 Flash REST API** | Multilingual entity extraction, zero-shot intent parsing, automated workflow generation |
| **Language Translation**| **Azure Cognitive Services Translator** | Real-time translation interceptor translating task titles and descriptions on the fly |
| **Push Infrastructure** | **Firebase Admin SDK (v13.7+)** | Multicast FCM notifications targeted by user ID, project assignment, or role |
| **Caching** | **@nestjs/cache-manager & Cache Manager** | Ephemeral in-memory caching for high-read endpoints (projects, contractors, shifts) |
| **File Handling** | **Multer & Express Buffer Streaming** | Receipt attachment storage and direct file binary streaming for secure task documents |
| **Hosting & DevOps** | **Render / Docker / GitHub Actions** | Containerized deployment (`Dockerfile`), keep-alive ping engine to prevent sleep cycles |

---

## 4. Role-Based Access Control (RBAC) Matrix

SiteSync implements strict Role-Based Access Control across all backend endpoints and client UI navigation:

| Capability | Super Admin (`super_admin`) | Admin (`admin`) | Site Manager (`site_manager`) | Viewer (`viewer`) |
|---|:---:|:---:|:---:|:---:|
| **Initial Master Setup** | &check; (Once) | &cross; | &cross; | &cross; |
| **User & Role Management** | &check; (Full) | &check; (Roles) | &cross; | &cross; |
| **Supervision Feed Audit Log** | &check; | &check; | &cross; | &cross; |
| **Create / Delete Projects** | &check; | &check; | &cross; | &cross; |
| **Assign Users to Projects** | &check; | &check; | &cross; | &cross; |
| **Manage Flats & Common Areas**| &check; | &check; | &check; | &cross; (Read only) |
| **Create / Update Tasks** | &check; | &check; | &check; | Update own |
| **AI Milestone & Subtask Gen** | &check; | &check; | &check; | &cross; |
| **Log Labour Attendance** | &check; | &check; | &check; | &cross; |
| **Export Excel Reports** | &check; | &check; | &check; | &cross; |
| **Request Materials** | &check; | &check; | &check; | &check; |
| **Approve / Deliver Materials** | &check; | &check; | &check; | &cross; |
| **Upload Progress Photos** | &check; | &check; | &check; | &cross; (Read only) |

---

## 5. Domain Entities & Data Model

The primary data collections within MongoDB include:

```mermaid
erDiagram
    PROJECT ||--o{ FLAT : contains
    PROJECT ||--o{ MILESTONE : schedules
    PROJECT ||--o{ TASK : organizes
    PROJECT ||--o{ ATTENDANCE : logs
    PROJECT ||--o{ MATERIAL_REQUEST : orders
    PROJECT ||--o{ PROJECT_MEMBER : assigns
    PROJECT ||--o{ PROJECT_IMAGE : captures

    USER ||--o{ PROJECT_MEMBER : participates
    USER ||--o{ TASK : assigned_to
    USER ||--o{ ATTENDANCE : records
    USER ||--o{ ASSISTANT_MESSAGE : prompts

    FLAT ||--o{ TASK : scopes
    MILESTONE ||--o{ TASK : benchmarks
    TASK ||--o{ TASK_ATTACHMENT : attaches
    TASK ||--o{ MATERIAL_REQUEST : requires

    VENDOR ||--o{ MATERIAL_REQUEST : supplies
    CONTRACTOR ||--o{ ATTENDANCE : provides
```

### Key Schemas:
1. **`User`**: Phone number (SMS auth), email, hashed password, role (`super_admin`, `admin`, `site_manager`, `viewer`), FCM tokens.
2. **`Project`**: Name, physical site location, creation metadata, assigned members (`ProjectMember`).
3. **`Flat`**: Project reference, flat number / unit code (e.g. `B-402`), category (`residential`, `commercial`, `common_area`), completion status.
4. **`Milestone`**: Sequential construction phases (`order`, `title`, `description`, `start_date`, `target_date`, `status`, computed task progress percentage).
5. **`Task`**: Title, description, translations (`en`, `hi`, `bn`), priority (`low`, `medium`, `high`), status (`todo`, `in_progress`, `completed`), assigned users, `flat_id`, `milestone_id`, subtask checklists, and follow-up notes.
6. **`Attendance`**: Date, project, contractor name, labour counts (`labourers_count`, `mistris_count`, `maati_kata_count`, `santras_count`), work description, and recording manager.
7. **`MaterialRequest`**: Item name, quantity, unit, urgency (`low`, `medium`, `high`, `urgent`), status (`pending`, `approved`, `ordered`, `delivered`, `rejected`), vendor reference, delivery receipt URL, and receipt image buffer.
8. **`AssistantMessage`**: Raw voice/text input, extracted intent, parsed JSON payload, execution confirmation state (`pending`, `executed`, `cancelled`), and assistant conversational reply.

---

## 6. Core Features in Detail

### 6.1 Agentic AI Site Assistant (Gemini Flash)
- **Natural Multilingual NLP:** On-site supervisors can type or speak in English, Bengali script (বাংলা), or Romanized Bengali ("Banglish") (e.g., *"rupayan aster harkash 4 labour 5 mistri"* or *"flat 403 tiles dhalai complete"*).
- **Domain Lexicon Understanding:** Native understanding of South Asian construction terminology:
  - *Labour / Lebar / লেবার:* General un-skilled labour headcount.
  - *Mistri / Rajmistri / মিস্ত্রি:* Master mason / skilled artisan headcount.
  - *Santras / Shuttering / সান্ত্রাস:* Formwork and carpentry labour headcount.
  - *Maati Kata / মাটি কাটা:* Earth excavation / trench digging headcount.
  - *Work types:* *Dhalai* (concrete casting), *Putty*, *Plaster*, *Gathuni* (brickwork), *Wiring*, *Plumbing*.
- **Intent & Fuzzy Entity Extraction:** Classifies intent as `attendance`, `task`, or `unknown`. Fuzzy matches spoken project names to valid database IDs and flat unit numbers.
- **Human-in-the-Loop Confirmation:** Returns an interactive confirmation card in the app. The manager verifies the parsed numbers and taps **Execute** (committing directly to DB) or **Cancel**.
- **AI Construction Milestone & Workflow Generator:** Automatically generates an entire milestone roadmap with nested subtasks for a full building or specific flat unit based on custom prompts.
- **AI Subtask Decomposer:** One-click decomposition of complex macro tasks (e.g., "Bathroom Waterproofing") into step-by-step field checklists.
- **Supervision Feed:** Company-wide audit feed for Super Admins to monitor all AI interactions, parsed actions, and execution statuses.

---

### 6.2 Task & Milestone Execution (Kanban & Infinite Rollover Calendar)
- **Dual View Modes:**
  - **Kanban Board:** Segmented into *To Do*, *In Progress*, and *Completed* columns with live filtering by milestone, flat unit, assignee, or text search.
  - **Infinite Visual Rollover Calendar:** Calendar view powered by an automated rollover engine. Overdue or unfinished tasks automatically roll forward day by day to the current date until officially signed off.
- **Interactive Checklists & Subtasks:** Granular tracking of subtasks with order sorting and user attribution upon completion.
- **Follow-up Note System:** Site supervisors can flag tasks with `needs_follow_up: true`. Admins can inspect open follow-ups, resolve them with resolution notes, and track accountability.
- **Task-Level Material Workflow:** Request building materials directly within the specific task requiring them.

---

### 6.3 Field Labour Attendance & Excel Payroll Reporting
- **Contractor-Based Daily Headcounts:** Daily logging of workers supplied by specific contracting agencies broken down by trade skills (*Labourers*, *Mistris*, *Maati Kata*, *Santras*).
- **Automated Summary Metrics:** Instant computation of daily total workforces across all active contractors.
- **Excel Export Engine:** Direct generation of formatted `.xlsx` spreadsheets on mobile or desktop, filtered by contractor, date range (*daily*, *weekly*, *monthly*, *custom*), ready to be dispatched via WhatsApp, Email, or Slack for contractor billing and payroll audits.

---

### 6.4 Material Requisition & Vendor Lifecycle
- **End-to-End Procurement Lifecycle:** Tracks requisitions through `Pending` &rarr; `Approved` &rarr; `Ordered` &rarr; `Delivered` &rarr; `Rejected`.
- **Urgency Matrix:** Categorized urgency flags (`Urgent`, `High`, `Medium`, `Low`) with target delivery deadlines.
- **Delivery Verification & Digital Receipts:** When materials arrive on site, managers capture photo receipts directly from their camera. Receipts are stored on Cloudinary or retained as binary data in MongoDB, creating an unalterable audit trail.
- **Vendor Directory:** Pre-seeded and custom vendors cataloged by supply categories (Cement, Steel, Tiles, Electrical, Plumbing).

---

### 6.5 Media Gallery & Native OS Share Target
- **Cloudinary Visual Progress Gallery:** Timeline of high-resolution site progress photos categorized by project, date, and captions.
- **Native OS Share Target (`Receive Sharing Intent`):** Eliminates the need to switch between apps. When an engineer receives inspection photos or blueprints on WhatsApp or email, they hit "Share" &rarr; select **SiteSync** &rarr; pick Project & Flat &rarr; and the files are automatically uploaded and linked to the task.
- **Unread Progress Tracking:** Visual badges alert managers and executives to unseen progress photos and updated flat tasks since their last session.

---

### 6.6 Adaptive Multi-Platform UI & Internationalization
- **Windows Desktop Customization:** Dedicated desktop layouts with glassmorphism containers, responsive `NavigationRail`, custom window title bars, and standalone Windows `.bat` installer packaging.
- **Dynamic Azure Translation Interceptor:** The backend inspects incoming `Accept-Language` headers. If a task was created in English but requested by a Bengali-speaking supervisor, the Azure Cognitive Translation Interceptor dynamically translates titles and descriptions on the fly.
- **Accessibility & Density Controls:** Customizable font scale presets (Standard, Large, Extra Large) and seamless Light/Dark theme switching.
- **Cloud Sleep Prevention (`KeepAliveService`):** Background ping service issuing lightweight `/health` calls every 10 minutes to maintain active server status on free-tier container deployments (e.g., Render).

---

## 7. UI & UX Architecture

SiteSync's UI is crafted around a core philosophy: **zero friction and high contrast for non-technical field workers outdoors in direct sunlight, paired with high-density, polished productivity dashboards for office executives on desktop monitors.**

### 7.1 Design System & Visual Tokens

#### Color Palette
The interface utilizes an adaptive palette with deep navy and amber accents, ensuring clear status differentiation and low visual clutter:

| Token | Light Mode | Dark Mode | Usage |
|---|---|---|---|
| **Primary** | `#16324F` (Deep Navy) | `#8FB8FF` (Soft Indigo) | Main navigation headers, primary buttons, active state indicators |
| **Accent** | `#D79A45` (Warm Amber) | `#FFC978` (Warm Gold) | Highlights, alert badges, focus rings, callout borders |
| **Background** | `#F2F5F9` (Soft Cool Gray) | `#09111F` (Midnight Void) | Scaffold background, page canvas |
| **Surface** | `#FFFFFE` (Pure White) | `#0F1B30` (Dark Slate) | Cards, bottom sheets, dialog modals, navigation bars |
| **Text Primary** | `#162235` (Dark Ink) | `#F4F7FC` (Crisp Off-White) | Headings, high-contrast labels, active task titles |
| **Text Secondary**| `#66758B` (Slate Gray) | `#A7B5CB` (Muted Blue-Gray) | Metadata, timestamps, captions, placeholder hints |
| **Success** | `#27AE60` (Emerald Green) | `#27AE60` (Emerald Green) | Completed tasks, attendance confirmed, delivered materials |
| **Warning** | `#F39C12` (Vibrant Amber) | `#F39C12` (Vibrant Amber) | In-progress tasks, ordered items, follow-ups required |
| **Danger** | `#E74C3C` (Crimson Red) | `#E74C3C` (Crimson Red) | Overdue tasks, rejected material requests, delete actions |

#### Typography & Dynamic Font Scaling
- **Font Family:** **Inter** (via Google Fonts) across all platforms for legibility on low-resolution field mobile devices.
- **Hierarchy:**
  - **Heading:** 20px / FontWeight 600
  - **Body:** 14px / FontWeight 400
  - **Label:** 12px / FontWeight 500, letter-spaced (1.0) and capitalized for chip badges and timestamps
- **Accessibility Font Presets:** Three user-selectable text density presets with immediate live preview:
  - *Standard (100%):* Optimized for standard screens and high information density.
  - *Large (115%):* Enhanced readability for field use under glare.
  - *Extra Large (130%):* Maximum accessibility for elder or sight-impaired site supervisors.

#### Reusable Component Library (`app/lib/widgets/`)
- **`AppCard`**: Uniformly styled cards with subtle borders (`alpha: 0.15`), rounded radii (16px), and adaptive surface fills.
- **`AppButton`**: Touch-friendly buttons (min height 48px) with loading spinners, haptic feedback, and filled/outline variants.
- **`AppTextField`**: Inputs featuring icon prefixes, clear buttons, inline validation, and contrast borders.
- **`LoadingOverlay`**: Non-blocking shimmer skeletons and modal blur overlays.
- **`UnreadBadge`**: Real-time pulsing badge indicator bound to local snapshot hashes.
- **`DesktopSectionShell`**: Desktop wrapper introducing category eyebrows, title, subtitle, and KPI metrics chips.

---

### 7.2 Platform-Adaptive UX Strategy

```mermaid
flowchart LR
    subgraph MobileUX["Mobile Field Experience (Android & iOS)"]
        direction TB
        M_Nav["Bottom Navigation Bar (4 Destinations)"]
        M_FAB["Global Floating Action Button"]
        M_Sheet["QuickActionSheet (Task / Attendance)"]
        M_Touch["Full-screen Modals & Pull-to-Refresh"]
        M_Share["Native Share Sheet Integration"]
    end

    subgraph DesktopUX["Desktop Enterprise Experience (Windows, macOS, Web)"]
        direction TB
        D_Rail["Vertical NavigationRail (Glassmorphism)"]
        D_Shell["DesktopSectionShell with KPI Metric Cards"]
        D_Grid["Multi-column Split Layouts (Master-Detail)"]
        D_Backdrop["Acrylic / Gradient Window Backdrops"]
        D_Keys["Keyboard Shortcuts & Instant Filter Bars"]
    end
```

- **Field Mobile Experience:**
  - Ergonomically mapped for one-thumb operation on site.
  - Bottom navigation bar with large touch targets.
  - Bottom sheets for quick logging (`QuickActionSheet`, `AiMilestoneGeneratorSheet`).
  - Haptic feedback and clear visual confirmations to prevent duplicate submissions.
- **Office Desktop Experience:**
  - Acrylic window backdrops and frosted glass containers (`AppTheme.buildGlassContainer`).
  - Vertical `NavigationRail` maximizing horizontal space for Kanban boards and wide data grids.
  - Dense master-detail panes allowing simultaneous viewing of projects, flats, and task details.

---

### 7.3 Screen-by-Screen User Journey & Interfaces

#### 1. Authentication Shell (`LoginScreen`, `SignupScreen`, `ForgotPasswordScreen`)
- **Dual Flow:**
  - **Mobile On-Site Workers:** Fast, frictionless Phone Number + SMS OTP login via Firebase Authentication (no password needed).
  - **Desktop / iOS Managers:** Email + Password login with "Remember Me" session caching and self-service password reset.
- **Desktop Split Shell:** Left branded marketing panel featuring logo and company credentials, right clean authentication card.

#### 2. Main Navigation Shell (`MainShellScreen`)
- Houses the persistent application navigation with 4 key destinations:
  1. 📁 **Projects** (`/projects`): Company project workspaces.
  2. ✅ **My Tasks** (`/my-tasks`): Filtered personal task feed.
  3. 📊 **Activity Dashboard** (`/dashboard`): Cross-project activity audit stream.
  4. 🤖 **AI Assistant** (`/assistant`): Voice/text conversational site supervisor.
- **Global FAB (`QuickActionSheet`):** Floating action button available across all screens to instantly log a task or record contractor attendance without navigating away.

#### 3. Projects Hub (`ProjectsScreen`)
- Cards for every assigned project showing project name, site location, member avatars, progress bar, and unread notification dots.
- Search and filter bar for rapid project switching.
- Admin FAB for adding new construction sites.

#### 4. Project Workspace Dashboard (`ProjectDashboardScreen`)
The core workspace shell housing 5 operational sub-tabs:
- **Tab 1: Tasks (`TasksTab`):**
  - Interactive Kanban columns (*To Do*, *In Progress*, *Completed*).
  - Top filter chips for Milestone, Flat Unit, "Assigned to Me", and text search.
  - Floating action buttons for Task Creation and the **AI Milestone Generator**.
- **Tab 2: Material Requests (`MaterialRequestsScreen`):**
  - **Requests View:** Cards with urgency chips (*Urgent*, *High*, *Medium*, *Low*), status progression pills, and delivery receipt thumbnail viewer.
  - **Vendors View:** Catalog of material vendors with one-tap telephone dialer (`url_launcher`) and trade categories.
- **Tab 3: Rollover Calendar (`CalendarScreen`):**
  - Interactive month/week calendar powered by `TableCalendar`.
  - Date markers highlighting due dates.
  - **Infinite Visual Rollover Engine:** Displays all active and rolled-over pending tasks for any selected day.
- **Tab 4: Labour Attendance (`AttendanceScreen`):**
  - Date picker with quick presets (*Daily*, *Weekly*, *Monthly*, *Custom*).
  - Contractor cards with counter spinners for **Labourers**, **Mistris**, **Maati Kata**, and **Santras**.
  - Total on-site workforce counter.
  - **Export to Excel** button generating an `.xlsx` file and launching the OS share sheet.
- **Tab 5: Visual Progress Gallery (`GalleryTab`):**
  - Grid of high-res inspection images hosted on Cloudinary.
  - Filterable by date with captions and photo author attribution.
  - Full-screen lightbox viewer with pinch-to-zoom and export actions.

#### 5. Flat & Unit Detail Workspace (`FlatTasksScreen`)
- Unit-level checklist displaying all tasks assigned to a specific apartment (e.g. *Flat 402*) or common area.
- Percentage progress indicator.
- Interactive checklist items with animated strikethroughs.
- Task copy action allowing supervisors to replicate task checklists across standard floor plans.

#### 6. AI Assistant Interface (`AssistantScreen`)
- **Chat View:**
  - Conversational messaging interface with timestamped bubbles.
  - **Interactive Confirmation Cards:** Extracted JSON parameters rendered into clear cards displaying detected project, flat, contractor, worker headcounts, and work descriptions.
  - Action buttons: **Execute** (one-tap write to DB) and **Cancel**.
- **Supervision Feed Tab (Admin/Super Admin only):**
  - Executive audit feed showing all AI assistant messages across the company with filters for date range, execution status, and staff member.

#### 7. Personal Task Command Center (`MyTasksScreen`)
- Tabbed view (*All*, *To Do*, *In Progress*, *Completed*) dedicated to tasks assigned directly to the logged-in user.
- Project dropdown filter for multi-site managers.

#### 8. Native OS Share Receiver (`ShareToTaskScreen`)
- Full-screen wizard activated when photos or PDFs are shared into SiteSync from external apps (WhatsApp, Gallery, Camera):
  - **Step 1:** Select Target Project.
  - **Step 2:** Select Target Flat / Unit.
  - **Step 3:** Select Specific Task.
  - **Step 4:** Automatic upload to Cloudinary and attachment linking.

#### 9. Workspace Settings & Personalization (`SettingsScreen`)
- Appearance selector (System / Light / Dark).
- Language picker (English / Hindi / Bengali) dynamically switching UI labels.
- Text scale selector with live preview heading and body cards.
- Server connectivity diagnostics and Keep-Alive status.

#### 10. User Administration (`UserManagementScreen`)
- Available only to Admins and Super Admins.
- User directory with search, contact details, role badges, and an interactive project assignment modal.

---

## 8. Directory Structure

```
SiteSync/
├── app/                               # Flutter Multi-Platform Client
│   ├── android/                       # Android native manifest, gradle, & Shorebird config
│   ├── ios/                           # iOS native Runner project & entitlements
│   ├── windows/                       # Windows native C++ runner, desktop assets, packaging
│   ├── macos/ & linux/ & web/         # Additional desktop and web targets
│   ├── assets/                        # Brand logos, icons, and vector graphics
│   └── lib/
│       ├── l10n/                      # ARB files (app_en.arb, app_hi.arb, app_bn.arb)
│       ├── models/                    # Domain models (UserRole, AssistantMessage, etc.)
│       ├── state/                     # Riverpod state providers (auth, projects, unread, etc.)
│       ├── screens/                   # Application screens:
│       │   ├── dashboard_screen.dart          # Executive overview & activity log
│       │   ├── projects_screen.dart           # Active project workspaces listing
│       │   ├── project_dashboard_screen.dart  # Multi-tab project workspace shell
│       │   ├── tasks_tab.dart                 # Kanban board & milestone task view
│       │   ├── flat_tasks_screen.dart         # Unit-level checklist & task details
│       │   ├── calendar_screen.dart           # Infinite rollover timeline calendar
│       │   ├── attendance_screen.dart         # Labour logs & Excel export
│       │   ├── material_requests_screen.dart  # Procurement & vendor tracking
│       │   ├── gallery_tab.dart               # Visual progress photo diary
│       │   ├── assistant_screen.dart          # AI chat & supervision feed
│       │   ├── share_to_task_screen.dart      # Native share extension receiver
│       │   ├── user_management_screen.dart    # Admin user and role configuration
│       │   └── settings_screen.dart           # Theme, language, font scale settings
│       ├── services/                  # Network client (Dio), FCM, file openers, keep-alive
│       ├── theme/                     # AppTheme styling, color tokens, typography
│       └── widgets/                   # Reusable UI components, modals, and sheets
│
├── backend/                           # NestJS 11 TypeScript API
│   ├── src/
│   │   ├── assistant/                 # Gemini Flash AI agent, intent parser, workflow gen
│   │   ├── attendance/                # Labour attendance CRUD & aggregation
│   │   ├── auth/                      # Passport JWT, Firebase phone auth, RBAC guards
│   │   ├── common/                    # MongoDB ObjectId / UUID translation helpers
│   │   ├── contractors/               # Sub-contractor registry
│   │   ├── flats/                     # Project flats, blocks, and common area schemas
│   │   ├── materials/                 # Material requests, receipts, and vendor directory
│   │   ├── milestones/                # Construction phase milestone management
│   │   ├── notifications/             # Firebase Cloud Messaging multicast dispatch
│   │   ├── projects/                  # Project CRUD, memberships, and photo records
│   │   ├── shifts/                    # Worker shift scheduling
│   │   ├── tasks/                     # Tasks, subtasks, notes, and attachment management
│   │   ├── translation/               # Azure Cognitive Services dynamic translation
│   │   ├── users/                     # User entity and role administration
│   │   ├── app.module.ts              # Root NestJS module configuration
│   │   └── main.ts                    # Bootstrap entrypoint, CORS, and compression
│   ├── scripts/                       # Migration utilities (e.g., PostgreSQL -> MongoDB)
│   ├── Dockerfile                     # Multi-stage production container definition
│   └── package.json                   # Dependencies & build scripts
│
├── build_windows_installer.bat        # Windows desktop standalone installer packager
├── firebase.json                      # Firebase project configuration
└── plan.md                            # Original development roadmap & specification
```

---

## 9. Summary of Project Value

**SiteSync** transforms fragmented, error-prone construction site reporting into an integrated, real-time digital workflow. By pairing modern multi-platform client technology (**Flutter**) with a resilient, cloud-ready backend (**NestJS + MongoDB**) and cutting-edge generative AI (**Google Gemini** + **Azure Translator**), the platform bridges the communication gap between field workers on muddy job sites and project executives in corporate offices.
