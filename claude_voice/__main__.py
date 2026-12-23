"""Typed version of the assistant: run `python3 -m claude_voice` and write what you would say."""
import threading

from .app import App


def main():
    app = App(speak=lambda text: print(f"\nClaude: {text}", flush=True))
    app.start()
    busy = threading.Lock()  # one brain turn at a time

    def attempt(work, value):
        with busy:
            try:
                work(value)
            except Exception as error:
                app.speak(f"Something went wrong. {error}")

    def reports():
        while True:
            attempt(app.report_finished, app.finished.get())

    threading.Thread(target=reports, daemon=True).start()
    print("Write what you would say. Press Control-D to stop.")
    try:
        while True:
            text = input("\nYou: ").strip()
            if text:
                attempt(app.hear, text)
    except (EOFError, KeyboardInterrupt):
        print()
    finally:
        app.server.close()
        app.brain.claude.stop()
        app.courier.claude.stop()


if __name__ == "__main__":
    main()
