"""The tools of the assistant, for any Claude: the brain, its helpers, and the sessions it starts.

This runs as a small MCP server next to that Claude, and passes each call on to the running assistant.
"""
import json
import socket
import sys

from .config import ROOT, SOCKET

NAME = "voice"


def tool(name, description, /, optional=(), **parameters):
    properties = {key: {"type": "string", "description": text} for key, text in parameters.items()}
    return {"name": name, "description": description, "inputSchema": {
        "type": "object", "properties": properties, "required": [key for key in parameters if key not in optional]}}


EVERYONE = [
    tool("hands", "Use a Mac app by the names of its buttons and texts: read what it shows, press, type, use menus. The first choice"
                  " for anything inside an app, because it is fast. It sees no pictures, and says so if it could not do it.",
         app="the name of the app", goal="everything to do or read in that app, and what to report back word for word"),
    tool("mac_control", "The Claude session that sees the screen and controls the whole Mac and the browser. Much slower than hands."
                        " Only for pictures, layout, drawing, work on websites, and what hands could not do.",
         goal="the complete goal, and what to report back"),
    tool("ask_session", "Send a message to one of the user's Claude sessions and get its answer. A session knows its own project and"
                        " can work in it. Closed ones open again. To only know what it said or how it is going, read it instead.",
         ref="the ref of the session", message="the complete message"),
    tool("sessions", "The user's Claude sessions, with their folder, status and when they were last used."),
    tool("read_session", "What was said last in a session, without disturbing it.", ref="the ref of the session"),
    tool("folders", "Find project folders on this Mac by a name that may be misheard.", name="the name"),
    tool("look", "Run a shell command that only looks: files, folders, git, the system. Nothing can be changed, and there is no"
                 " network. At most 10 seconds.", command="the command, also with pipes"),
    tool("music", "Control the music app at once.",
         command="play, pause, next, previous, louder, quieter, volume and a number, song and what to search for, liked, liked shuffled,"
                 " repeat one, repeat all, repeat off, mode Video, or mode Song"),
    tool("open", "Open an app or a website for the user.", target="the name of an app, or an https address"),
]
BRAIN = EVERYONE + [
    tool("helper", "Give a task to a capable helper with commands, files, the web and all of these tools. For anything that takes more"
                   " than a moment: searching the web, reading or changing files, GitHub, several steps in a row.",
         goal="the complete task, with everything it needs to know"),
    tool("start_session", "Start a Claude session of its own for complex or long work that the user may want to open and follow. It has all"
                          " of these tools too.", optional=("folder",),
         title="2 to 4 words", goal="the complete task", folder="full path of the project to work in. Leave out for general work"),
    tool("answer_permission", "Pass on the user's own yes or no to a waiting permission. Only for what they just said themselves.",
         ref="the ref of the permission", answer="yes or no"),
    tool("stop_job", "Stop work that is going on.", job="the number of the job, or all"),
]


def config(who):
    """What to give to Claude Code as --mcp-config. who is "brain" or "worker"."""
    server = {"command": sys.executable, "args": [str(ROOT / "bin/tools"), who], "timeout": 3_600_000}
    return json.dumps({"mcpServers": {NAME: server}})


def call(who, name, arguments):
    with socket.socket(socket.AF_UNIX) as link:
        link.connect(str(SOCKET))
        link.sendall(json.dumps({"hello": "tool", "who": who, "name": name, "arguments": arguments}).encode() + b"\n")
        return json.loads(link.makefile().readline())


def answer(who, request):
    method, given = request["method"], request.get("params") or {}
    if method == "initialize":
        return {"protocolVersion": given.get("protocolVersion", "2025-06-18"), "capabilities": {"tools": {}},
                "serverInfo": {"name": NAME, "version": "1"}}
    if method == "tools/list":
        return {"tools": BRAIN if who == "brain" else EVERYONE}
    if method == "tools/call":
        try:
            text = call(who, given["name"], given.get("arguments") or {})
        except (OSError, ValueError):
            return {"content": [{"type": "text", "text": "The assistant is not running"}], "isError": True}
        return {"content": [{"type": "text", "text": text}]}
    return {}


def serve(who):
    for line in sys.stdin:
        request = json.loads(line)
        if "id" in request:
            print(json.dumps({"jsonrpc": "2.0", "id": request["id"], "result": answer(who, request)}), flush=True)
