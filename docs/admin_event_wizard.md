# Admin Event Setup Wizard (operators)

Create and edit booth events on the iPad without hand-editing JSON. Content is written to **Files → On My iPad → VIVITOK Booth → BoothContent**.

## Access

1. Triple-tap the top-left corner of the attract screen.
2. Enter the admin PIN.
3. Open **Events → Manage events…** (booth must be **idle**).

## Create an event (6 steps)

| Step | What you set |
| --- | --- |
| **1. Basics** | Event ID (slug), display name, gallery URL, optional Google review URL, print/sticker limits |
| **2. Modes** | Which capture patterns guests see (`single_4x6`, `grid_4x6`, `strip_2x6`, optional `boomerang`, `gif_loop`) |
| **3. Templates** | Add frames: **preset layout + overlay PNG**, or **link shared layout JSON** and add an event overlay |
| **4. Poses** | Optional pose gallery images |
| **5. Stickers** | Optional sticker PNGs |
| **6. Review** | Validation summary, **Save event**, optionally set as active event |

Recommended overlay size: **1200×1800 px** transparent PNG aligned to VIVITOK safe zones for the chosen preset.

## Edit an event

From **Manage events**, tap **Edit** on an existing event. Event ID is fixed after creation.

## Swipe to delete

| Where | Action |
| --- | --- |
| **Manage events** | Swipe an inactive event → **Delete** (not available for the **active** event). |
| **Templates** (step 3) | Swipe a template → **Delete**, then **Save event**. Per-event layout JSON and overlays only—not shared `BoothContent/templates/`. |
| **Template editor → Overlay** | Swipe the overlay row → **Delete**. |
| **Poses** (step 4) | Swipe a pose → **Delete**, then **Save event**. |
| **Stickers** (step 5) | Swipe a sticker → **Delete**, then **Save event**. |

Unsaved imports are removed immediately from the draft. Saved files under `events/{eventId}/` are removed when you **Save event** (poses/stickers/templates/overlays for that event).

## Reindex from folder

Use when you copied files via the Files app:

- **Admin → Reindex active event from folder**, or
- **Manage events → Reindex** on a specific event.

Reindex scans `events/{eventId}/templates/*.json`, `poses/*.png`, and `stickers/*.png`, rebuilds catalog entries, and **keeps** display name and URLs when possible. Voice aliases and titles are preserved when the same file names match.

## On-device acceptance checklist

- [ ] Create event with one preset template and set active; guest session setup shows the template.
- [ ] Link layout to shared `grid_4x6_sample.json` with a new overlay; validation passes after save.
- [ ] Edit display name only; save; guest flow unchanged aside from labels.
- [ ] Drop a pose PNG into `events/{id}/poses/`; reindex; pose appears in setup.
- [ ] Manage events / save disabled while a guest session is in progress.
- [ ] Invalid or duplicate event ID blocked on step 1.