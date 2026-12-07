# Ephemeral UI Screenshot Capture (`devflow.pr` Step 1b)

1. **Detect UI changes:** Inspect `plan.md` for `[ui]` markers or git diff for frontend/UI paths (`.tsx`, `.jsx`, `.vue`, `.html`, `lib/ui/`, `src/app/`, Flutter widgets).
2. **Headless / non-UI bypass:** Backend/data-only features or missing display/browser/emulator (`$DISPLAY` unset and no headless runner) → skip cleanly without failing.
3. **Capture to `/tmp/`:** Save preview to `/tmp/devflow-ui-preview-[NNN]-[feature-name].png` (Playwright screenshot, browser agent, `adb exec-out screencap -p`, or `xcrun simctl io booted screenshot`).
4. **Zero-clutter guarantee:** Never save screenshots inside the repo working directory.
5. **Manual attach:** `gh` cannot upload images; report the `/tmp/` path in Step 6 so the developer drags it into the PR (never reference `/tmp/` inside the PR body).
