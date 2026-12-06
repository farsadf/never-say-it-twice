**Their words:**

Polish the demo video with a voice-over.

Voice-over

Write a short narration script that follows the existing cuts: what the plugin is, session 1 (R1 kept), session 2 (the correction kept as R2), session 3 (R1 caught), and the memory file at the end. Keep it plain and under about 300 words so it fits the video.

Show me the script and the timing per section before generating any audio. Don't call ElevenLabs until I approve it.

Use the ElevenLabs API key in .env at the root of the project. Read it from the file into the request only. Never print it, log it, copy it anywhere, or put it in a command line that could end up in a transcript or the work log.

Use a calm, neutral English voice. Suggest two voices and I'll pick one.

Output

Keep the original silent video untouched and write the new one next to it as never-say-it-twice-demo-voiced.mp4.

The total must stay at or under 3:00.

Nothing new goes into the plugin repo: no audio files, no key, no script containing the key.

**What I did:**

- I measured where each section starts and ends in the edited video.
- I wrote a narration script of about 250 words that follows those sections, with a time and word count for each.
- I suggested two calm English voices.
- I checked that the `.env` file exists at the workspace root, outside the plugin repo, without reading what is in it.
- I made no call to ElevenLabs and generated no audio.

**Files changed:**

none (this entry only).

**Where it stands:**

Waiting for them to approve the script and pick a voice before any audio is made.
