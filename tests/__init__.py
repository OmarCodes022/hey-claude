"""Set before anything loads the app, so tests never touch the running assistant."""
import os
import tempfile

os.environ["CLAUDE_VOICE_RECORDINGS"] = "/nonexistent"  # nobody's own words
os.environ["CLAUDE_VOICE_SOCKET"] = f"{tempfile.mkdtemp(dir='/tmp')}/v.sock"
