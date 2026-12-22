"""Starts the assistant: `python3 -m claude_voice`, or add `--type` to write instead of speaking."""
import signal
import sys
import threading
import time

from .conversation import Conversation


def log(who, text):
    print(f"{time.strftime('%T')} {who}: {text}", flush=True)


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    conversation = Conversation(log=log)
    conversation.start()
    try:
        if "--type" in sys.argv:
            for line in sys.stdin:
                if line.strip():
                    conversation.submit(line.strip())
            conversation.finish()
        else:
            conversation.screen.launch()
            log("Ready", 'say "Claude", then "Claude, send"')
            threading.Event().wait()
    except KeyboardInterrupt:
        pass
    finally:
        conversation.close()


if __name__ == "__main__":
    main()
