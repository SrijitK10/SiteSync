# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

- **Site Supervisors & Field Managers:** Working on active, high-friction construction sites. Need rapid attendance logging, task progress updates, photo uploads, and material receipts with minimal typing on mobile devices under outdoor sunlight and noise.
- **Corporate Administrators & Project Executives:** Working from office workstations or desktop computers. Need dense cross-project oversight, milestone tracking, contractor workforce audits, approval workflows, and one-click Excel reporting.
- **Subcontractors & Viewers:** Need role-gated read and status-update access to specific flat units and assigned tasks without exposure to company-wide financial or administrative data.

## Product Purpose

Eliminate the operational chaos, communication lag, and uncoordinated paper/WhatsApp logs typical of active construction projects. SiteSync bridges field supervisors and corporate executives by providing a unified, multi-platform platform for daily site progress, specialised labour attendance, structured task workflows, and material requisition tracking.

## Positioning

SiteSync is an enterprise construction management platform engineered specifically for South Asian / Indian field operations:
- **Multilingual AI Site Assistant:** Powered by Google Gemini, turning colloquial spoken/typed English, Bengali (বাংলা), and Romanized Bengali ("Banglish") into structured task and attendance records with human-in-the-loop verification.
- **Regional Workforce Alignment:** Tailored attendance registers tracking specific construction trades (*Labour / Lebar*, *Mistri*, *Santras / Carpenters*, *Maati-kata / Excavation*) with instant formatted Excel export for contractor billing.
- **Seamless Field Data Capture:** Native OS Share Extension ("Share-to-Task") transforming photos and PDF documents received in WhatsApp or cameras directly into tracked unit tasks.
- **Infinite Rollover Calendar:** Uncompleted tasks automatically roll forward day-to-day so unfinished site items are never buried or forgotten.

## Operating Context

- **Physical Field Conditions:** Outdoor jobsites, bright sun glare, dust, mud, high acoustic noise, intermittent mobile connectivity, and one-handed operation.
- **Office Workstation Environment:** Multi-window desktop workflows, data table inspection, payroll spreadsheet reconciliation, and project health monitoring.
- **Linguistic Reality:** Multilingual workforce operating interchangeably across English, Bengali, Hindi, and Banglish vernacular.
- **Physical Site Entities:** Organization centered on physical geography: Projects &rarr; Flats / Units / Common Areas &rarr; Milestones &rarr; Tasks &rarr; Subtasks.

## Capabilities and Constraints

- **Multi-Platform Flutter Client:** Native builds for Android, iOS, Windows Desktop (with custom Win32 glass UI and NavigationRail), macOS, and responsive Web.
- **Backend Architecture:** NestJS 11 TypeScript service with MongoDB Atlas, Firebase Authentication (phone OTP and email/password fallback), and Cloudinary CDN for progress media.
- **Role-Based Access Control:** Strict RBAC across four tiers: `super_admin`, `admin`, `site_manager`, and `viewer`.
- **Low-Bandwidth & Resilient Design:** Client-side caching, local draft persistence, and background server keep-alive mechanisms.
- **Real-Time Dynamic Translation:** Azure Cognitive Translation interceptor dynamically localizing task descriptions based on client `Accept-Language` headers.

## Brand Commitments

- **Product Name:** SiteSync (internally Rupayan / SiteSync).
- **Brand Assets:** Primary branding assets located at `logo.png` and `rppl.png`.
- **Design Voice:** Utilitarian, rugged, reliable, and unambiguous. Form follows field utility; status states must be instantly glanceable from arm's length.

## Evidence on Hand

- Core architecture and feature specification: `PROJECT_OVERVIEW.md`, `UPGRADE_IMPLEMENTATION_PLAN.md`, `README.md`.
- Existing Flutter frontend source tree under `app/lib/` with responsive layouts, localization keys (`app/lib/l10n/`), and custom UI themes.
- Existing NestJS backend source tree under `backend/src/`.
- Brand imagery: `logo.png`, `rppl.png`, and assets in `app/assets/`.

## Product Principles

- **Field Utility Over Decoration:** High-contrast glanceability, robust touch targets (minimum 48dp on mobile), and immediate execution feedback always outrank ornamental styling.
- **Human-in-the-Loop AI:** The AI Assistant structures colloquial and multilingual field input, but never commits changes to the database without explicit user confirmation via interactive preview cards.
- **Zero Lost Work:** Unfinished tasks never silently vanish into past dates; the rollover engine carries them forward until verified and signed off.
- **Speak Site Reality:** Use authentic local trade terminology (*Mistri*, *Labour*, *Santras*, *Maati-kata*) and physical building units rather than generic SaaS abstractions.

## Accessibility & Inclusion

- **Tri-Lingual Localization:** Full interface localization in English (`en`), Bengali (`bn`), and Hindi (`hi`).
- **Adjustable Text Density:** Standard, Large, and Extra Large typography options for readability under glare and varying user visual needs.
- **Environmental Contrast:** High-contrast light and dark themes accommodating rapid transitions between glaring outdoor daylight and unlit building basements.
