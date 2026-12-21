# FocusLock AI website + browser demo

Static, dependency-free product site and interactive demo. No build step; every file is served as-is.

## Run locally

```bash
# from the repository root
python3 -m http.server 4173 -d website
```

Open `http://127.0.0.1:4173/` for the marketing page and `http://127.0.0.1:4173/demo.html` for the demo.

## Files

| Path | Purpose |
|---|---|
| `index.html`, `site.css`, `js/site.js` | Product landing page |
| `demo.html`, `demo.css`, `js/demo.js` | Interactive demo shell, styles, and logic |
| `base.css` | Shared tokens and primitives |
| `assets/` | App icon, screenshots, Open Graph image |

## Demo notes

- Everything runs client-side with bundled sample data and a local scripted tutor. No Canvas, AI provider, analytics, or font requests are made.
- The demo is a simulation and says so in the UI. Library edits and the pasted note persist in `localStorage`; **Reset demo** clears them and restores the four sample documents.
- Exit flows mirror the Mac app: normal sessions require typing a fresh 32-character challenge and offer an immediate-recovery button; Deep Focus requires a 150-second cool-down, a 25+ word reflection (4,000-character cap), and the exact 343-character passage, with paste, drag-drop, and the context menu blocked. `⌃⇧⌘L` ends a session immediately in both modes. **Reset demo** in the top bar also works while the overlay is open.
- Tours: append `?tour=canvas`, `?tour=library`, `?tour=tutor`, or `?tour=deepfocus`. The query is removed after it applies.
- Deterministic test hook: `window.FocusLockDemo.getState()` returns the current view/timer/overlay/summary state, and `window.FocusLockDemo.advanceTime(ms)` advances the virtual clock without touching the real timer.

## Deployment

`.github/workflows/pages.yml` publishes the `website/` folder to GitHub Pages on pushes to `main` that touch `website/**` or the workflow itself. The live site is https://sollama123.github.io/ (served at the Pages root via [Sollama123.github.io](https://github.com/Sollama123/Sollama123.github.io), and also at https://sollama123.github.io/FocusLockAI/).

The repository has no license file; this site is part of the FocusLockAI repository and does not grant additional rights.
