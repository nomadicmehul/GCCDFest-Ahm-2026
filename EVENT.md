# Brief: welcome page for GCCDFest 2026

A simple welcome page for the audience. They will open it on their phones.

## What to build

- Route `GET /welcome` in `app/main.py` that returns an HTML page. Keep `GET /` as it is.
- A test in `tests/`: status 200, HTML content type, page contains "GCCDFest 2026".
- One self-contained page: inline CSS only. No JavaScript, no external fonts, images or CDNs,
  no new dependencies.

## Content (exactly this, in this order)

1. Two greeting lines, stacked, the same "how are you?" in Gujarati and German:
   `🇮🇳 કેમ છો, Ahmedabad?`
   `🇩🇪 Wie geht's, Ahmedabad?`
2. Big headline: `Welcome to GCCDFest 2026!`
3. `Google Cloud Community Day · Sat, 28 Nov 2026`
4. `From Local to Cloud Run: A Safe Path for AI-Written Code`
5. Small footer: `Written by Gemini CLI in a Docker Sandbox, deployed by Cloud Build`
   and `Revision: <value>`, where `<value>` is the `K_REVISION` environment variable,
   or `local` when it is not set.

Nothing else on the page.

## Style

- White background, text `#202124`, centred, lots of space.
- Headline in Google colours, one per word: `#4285f4`, `#ea4335`, `#fbbc04`, `#34a853`.
- Fonts: `system-ui, sans-serif`.
- Must fit a phone 360px wide with no sideways scrolling: include
  `<meta name="viewport" content="width=device-width, initial-scale=1">` and let long text wrap.
