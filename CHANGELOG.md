# Changelog

## 1.1.0

Changed
- A session can start with no study material and no API key. Missing keys are pointed out on Setup.
- Setup is reordered around the core loop; Start is always visible.
- Ending a normal session is one confirmation; the 32-character challenge is gone. Deep Focus is unchanged.
- Light and dark appearance; no animations when Reduce Motion is on.
- Anthropic default model is now `claude-sonnet-5-5` (a saved `claude-3-5-sonnet-latest` moves to it), with a larger output limit.

Added
- Recent sessions list with summary and export.
- The workspace reader opens any library document.
- Tutor errors appear inline with Try again and key settings.
- Interrupted sessions can be dismissed (nothing is deleted).
- Confirmation before removing a library document.
- VoiceOver labels on icon buttons.

Fixed
- The emergency shortcut works while another app is frontmost.
- Quitting, logging out or shutting down during a session saves focused time and the scratchpad.
- Streamed answers no longer redraw the tutor for every token.
- Typing pasted notes no longer re-chunks them on every redraw.
- Website canonical, social and demo links point at the live pages.
