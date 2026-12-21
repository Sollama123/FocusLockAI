# Changelog

## Unreleased

### Changed
- The Setup, summary, Canvas and settings screens now follow the system light or dark appearance. The locked study workspace stays dark.
- Canvas is an optional section below the Start button, so the main path (library, length, tutor, start) reads top to bottom.
- When Start is disabled because the library is empty, the screen now says why.
- Tutor replies are published to the screen at most about 20 times a second instead of once per streamed fragment, which means fewer view updates while a response streams.
- The focus timer wakes twice a second instead of four times, with timer tolerance, so it uses less CPU. Idle detection runs at the same rate.

### Fixed
- A unit test compared file paths without resolving `/var` symlinks and failed on macOS; it now compares resolved paths.
- Running the unit tests no longer shows a window or Dock icon (the hosted app sets a prohibited activation policy under XCTest).

### Website
- Open Graph and Twitter images are now a 1200x630 PNG with declared size (the old SVG is not shown by most link previews); the layout of the image no longer has overlapping text.
- Added `robots.txt` and `sitemap.xml`, an image and a price to the JSON-LD.

### Tests
- New offscreen render test draws the Setup screen in light and dark and checks the result.
