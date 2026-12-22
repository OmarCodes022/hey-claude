"""Starts the assistant: `python3 -m claude_voice`, or add `--type` to write instead of speaking."""
import signal
import sys
import threading
import time

from .conversation import Conversation
from .words import needs_hey


def log(who, text):
    print(f"{time.strftime('%T')} {who}: {text}", flush=True)


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    conversation = Conversation(log=log)
    conversation.start()
    conversation.app.warm_up()
    try:
        if "--type" in sys.argv:
            for line in sys.stdin:
                if line.strip():
                    conversation.submit(line.strip())
            conversation.finish()
        else:
            conversation.screen.launch()
            conversation.app.hands.launch()
            threading.Thread(target=conversation.app.hands.check, args=(conversation.app.speak,), daemon=True).start()
            log("Ready", f'say "{"Hey " if needs_hey() else ""}Claude", talk, and end with "send"')
            threading.Event().wait()
    except KeyboardInterrupt:
        pass
    finally:
        conversation.close()


if __name__ == "__main__":
    main()
