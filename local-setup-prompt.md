# Prompt: build the Clozr product-video pipeline from scratch (Claude Desktop → Code)

**Before you paste it, do these yourself (Claude can't):**
1. **ElevenLabs connector.** In Claude Desktop: **Settings → Connectors → Add custom connector**.
   - Name: `ElevenLabs`. URL: `https://api.elevenlabs.io/v1/mcp`.
   - Click Add, then sign in, choose your workspace and authorise.
   - Use this custom connector, not the one in the connector directory. The directory version has no image, video or music tools.
   - Generations spend your workspace's credits.
2. **An empty folder,** for example `~/clozr-videos`. In Claude Desktop, switch to **Code** and choose that folder.
3. **Inputs, in that folder:**
   - `inputs/recordings/`: the app screen recordings, **original quality** (transfer by cable or Drive, not WhatsApp), Brightpath demo org only, notifications off.
   - `inputs/brand/`: the Clozr logo (SVG preferred; otherwise a PNG at least 512 px).
   - `inputs/reference/`: any reference video as a local file (optional).
4. Paste everything below the line.

---

## Who you are working for

I'm making short product videos for **Clozr** (a CRM by Nexotech): 9:16 social cuts and 16:9 lessons, built in Remotion from real app recordings. Build the pipeline in this folder from nothing. Nothing gets copied from another machine.

Work in phases. After each phase, report briefly what ran, the key numbers, file paths and anything still open, then go on. **Stop and ask me** before:
- anything that spends ElevenLabs credits;
- downloading from YouTube or Instagram;
- installing anything system-wide.

## Phase 0: tools and connectors

1. **Check the basics.** Node 20+ (Remotion 4 and Playwright MCP both need it), Python 3.11+ and git. If any are missing, tell me the install command for this OS and wait. Don't install system ffmpeg.
2. **Playwright MCP.** Add a project-scoped `.mcp.json` in this folder:
   ```json
   { "mcpServers": { "playwright": { "command": "npx", "args": ["@playwright/mcp@latest", "--isolated"] } } }
   ```
   `--isolated` keeps logins out of a saved browser profile. Tell me to restart the session so it loads. If its first use reports a missing browser, run `npx playwright install chromium`.
3. **Remotion.** Create the project in `studio/` with `npx create-video@latest --skills`. If the project already exists, run `npx remotion skills add` inside it instead.
   - Remotion's old MCP server is shut down; the skills replace it.
   - Use `/remotion-best-practices` while writing compositions, and `/remotion-docs` to look up current APIs. Don't rely on memory for Remotion APIs.
   - Then run `npx remotion browser ensure`.
4. **ElevenLabs.** Confirm the ElevenLabs connector's tools are available. If they aren't, tell me to add the custom connector (see the top of this file).
   - **Never repeat a generation call to retry**: each call is a new, charged generation.
   - Always use `generations_count: 1`.
   - Pick the voice with `creative_list_voices`. We use **"Monika Sogam"**, model `eleven_v4`.
   - Transcribe takes with Scribe (`eleven_scribe_v1`) for word timings.
5. **Python environment.** Create `tools/.venv` and install `yt-dlp scenedetect opencv-python-headless numpy librosa soundfile imageio-ffmpeg pillow faster-whisper`.
   - All Python scripts use this venv. On Windows the interpreter is `.venv\Scripts\python.exe`; if bash scripts are awkward there, write `.ps1` equivalents.
6. **Project rules file.** Write `CLAUDE.md` in this folder containing the "Rules" section below, so later sessions follow it.

## Phase 1: brand theme and assets

- **`theme.json`** is the single source of the look. Every composition reads it.
  - **Palette:** navy `#00113B` (ink), lime `#BEDD34` (accent and highlight), white `#FFFFFF`, off-white `#F9FAFB` (canvas). Tints of navy are allowed for soft text and lines. No other brand colours.
  - **Fonts** (Google Fonts, OFL licence): download the `.woff2` files into `studio/public/brand/` and load them with `@remotion/fonts`.
    - Bricolage Grotesque, for headlines;
    - Manrope, for UI and captions;
    - Caveat, for handwritten notes in the "bold" style only.
  - **Video:** 1080×1920, 30 fps. Keep text and key content inside the safe zone, y 192–1536.
  - **Other keys:**
    - `style`: `minimal` (soft shadows, focus pull, no scribbles) or `bold` (outlined cards, hand-drawn marks);
    - CTA: "Book a demo", "link in bio";
    - byline: "by Nexotech".
- Put the logo from `inputs/brand/` in `studio/public/brand/`.

## Phase 2: turn the app recordings into frames

Write `tools/recordings.py`. It reads a `recordings` block in a JSON config, `{id: {file, redact: [[fromSec, toSec], ...]}}`, and writes `studio/public/rec/<id>/NNNN.jpg` at 30 fps (frame N = (N−1)/30 s).

- Use the venv's `imageio-ffmpeg` binary. Remotion's bundled ffmpeg has no `fps` or `select` filters.
- **Redaction:** never extract seconds inside a `redact` span, and delete any frame that lands in one. Any shot that uses a redacted second must fail the build.
  - Before extracting, scan each recording by reading sampled frames. **Flag anything that looks like a real phone number, email, or a real customer's name**, propose redact spans, and wait for me to confirm.
- Read each recording's size from ffprobe output (via imageio-ffmpeg). Store tap and annotation coordinates in **recording pixels**.

## Phase 3: reference analyzer

Write `tools/analyze_reference/analyze.py <url-or-path> --out refs/<name>/ [--max-images 40]`. Cache each stage, and redo one with `--force <stage>`.

1. **Get the video.** A local file is the default. Only download a URL with `yt-dlp` after I approve (it's against YouTube's terms), and keep downloads in `refs/raw/` (git-ignored). Write `meta.json` (duration, fps, size, aspect, audio yes/no).
2. **Cuts:** PySceneDetect `ContentDetector`, falling back to `AdaptiveDetector`. Detect fades from luma ramps.
3. **Motion:**
   - Farneback optical flow per shot, giving a camera-move guess.
   - **Motion events** from frame-difference peaks. Motion-graphics ads have few hard cuts; motion events carry their rhythm.
   - An activity curve per 0.5 s, plus the "% of time moving" (activity above 1.0).
4. **Colour:** k-means palette per shot and overall, plus brightness, contrast, saturation and temperature.
5. **Audio:** librosa tempo, beats and onsets. Report the % of cuts **and** motion events within ±60 ms of a beat. Run faster-whisper (base, int8, CPU) for any speech.
6. **Images**, never more than `--max-images` in total:
   - contact sheets of shot middles **plus a fixed 0.5 s grid** when cuts are few;
   - filmstrips of −0.4 to +0.4 s around cuts and the strongest motion events.
7. Write `analysis.json`.
8. **Vision pass (you):** read the sheets and strips, then write `style_spec.json` (pacing, beats, transitions, typography, captions, colour grade, hook, confidence notes) and a one-page `style_summary.md`.
   - Base motion claims on the numbers and the strips, not on "watching".
   - Say when optical flow disagrees with the frames.

## Phase 4: compositions (all in `studio/`, reading `theme.json`)

Build these three. Show me 6–10 preview stills of each before a full render.

1. **Story cut (narrated, 50–60 s, 9:16).** A real-feeling problem → app → payoff story, for example: a WhatsApp-style group chat in chaos; floating WhatsApp, Messages and Phone icons with climbing unread badges; a messy spreadsheet; on "Okay. Breathe." the phone home screen, a tap on the Clozr app, and the dashboard.
   - **Phone shots** play recording frames inside a device frame, with a cursor tapping real controls and a focus pull lifting the active field.
   - **Captions:** kinetic, word-timed from the Scribe transcript, plus an `.srt` file.
   - **Sound:** synthesised SFX (taps, whooshes, pops) and a music bed ducked 15 dB under the voice.
   - **Script:** draft it from what the recordings actually show and **get my approval before generating the take**.
   - **Build check:** the build verifies every script word against the transcript and fails on a mismatch.
2. **Reference-style ad (music only, about 35–45 s, 9:16).** Apply `style_spec.json`:
   - kinetic on-screen copy, two-tone navy, words blurring in one by one;
   - lifted UI cards from the recordings;
   - a 3D tunnel of app screens;
   - fly-in → counter, then a success burst, then the logo end card;
   - morph transitions (overlapping blur-and-scale) instead of cuts.

   Everything sits on a beat grid: `B(k) = round(k × 60 × 30 / BPM)`.
   - **Readability:** play recording steps (add lead: name, source, product, save; filter: source, score, apply) at roughly real speed, with one step word each, so viewers can follow.
   - **Music:** make the bed locally at the reference's BPM, from synthesised kick, hat and pad. Never use the reference's audio.
3. **A 15 s draft of (2),** for quick style checks.

**Every build ends with:**
- loudness `loudnorm=I=-14:TP=-1.5:LRA=11`, with the video stream copied;
- a cover still;
- a one-command rebuild script (`build.sh`, or `build.ps1` on Windows).

## Phase 5: spec-vs-render check

Run the analyzer on our own render and compare it with the reference: hard-cut rate, motion events, **% of time moving**, events on the beat, and palette.
- Fix the single biggest gap, re-measure, and report the before and after numbers.
- Check rendered frames for text leaving the safe zone and for taps that miss their controls.

## Rules (also go in CLAUDE.md)

- **Honesty:** show only real product behaviour, using numbers and names that are really in the recordings. No invented features, metrics or testimonials. Call out any marketing line that implies something the app doesn't do.
- **Data:** footage comes from the **Brightpath demo org** only. Never real customers. Redact real phone numbers and emails; the build must refuse redacted spans.
- **Logins:** never print, commit or save logins, API keys or `.env` values. Use Playwright with `--isolated`.
- **Approval:** don't upload, publish, post or push anything without asking me.
- **ElevenLabs:** ask before generating; never retry a generation; one take at a time; report credits used.
- **References:** for analysis only. Never put their footage, music, logos or distinctive graphics into our output.
- **Licences:** before commercial posting, Remotion needs a company licence if Nexotech has more than 3 employees (see `/remotion-license`), and ElevenLabs output needs a paid plan. Mention this once; don't block on it.
- **You can't hear audio:** say so, and ask me to listen.

## Done when

- `.mcp.json` (Playwright), the Remotion skills and the ElevenLabs connector all work, shown by one call each:
  - a Playwright screenshot of a page,
  - `/remotion-docs` answering a lookup,
  - `creative_list_voices`.
- `tools/recordings.py` and `tools/analyze_reference/analyze.py` run end to end on my files.
- The three compositions render, with outputs in `studio/out/`.
- You've given me the exact commands to rebuild each video, re-analyse a reference and open Remotion Studio.
