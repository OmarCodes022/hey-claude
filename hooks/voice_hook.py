#!/usr/bin/env python3
"""Passes Stop and PermissionRequest events to Claude Voice.

If the assistant is not running, this prints nothing and Claude asks on screen as usual.
"""
import json
import os
import socket
import sys
from pathlib import Path

# The Claude app asks these on a card of its own, which only accepts a click.
CLICK_ONLY = ("request_access", "request_full_control", "request_directory", "change_directory")
DEFAULT = Path(__file__).resolve().parent.parent / "state/voice.sock"
SOCKET = os.environ.get("CLAUDE_VOICE_SOCKET", str(DEFAULT))


def main():
    event = json.load(sys.stdin)
    if event.get("tool_name") == "AskUserQuestion":
        return
    try:
        with socket.socket(socket.AF_UNIX) as link:
            link.connect(SOCKET)
            if event.get("tool_name", "").split("__")[-1] in CLICK_ONLY:
                event["hook_event_name"] = "NeedsClick"
            link.sendall(json.dumps(event).encode() + b"\n")
            if event.get("hook_event_name") != "PermissionRequest":
                return
            reply = link.makefile().readline()
    except OSError:
        return
    if not reply:
        return
    allowed = json.loads(reply)["allowed"] is True
    decision = {"behavior": "allow"} if allowed else {"behavior": "deny", "message": "The user said no."}
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": decision}}))


if __name__ == "__main__":
    main()
