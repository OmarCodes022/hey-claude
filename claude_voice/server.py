"""One socket, open only to this user, for the hooks of Claude sessions and for the Mac app."""
import json
import select
import socket
import socketserver
import threading

from .config import SOCKET


def is_running():
    with socket.socket(socket.AF_UNIX) as link:
        return link.connect_ex(str(SOCKET)) == 0


class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        event = json.loads(self.rfile.readline())
        if event.get("hello") == "screen" and self.server.screen:
            self.server.screen.serve(self.rfile, self.wfile)
        elif event.get("hook_event_name") == "Stop":
            self.server.on_finished(event)
        elif event.get("hook_event_name") == "PermissionRequest":
            self._ask(event)

    def _ask(self, event):
        approval = self.server.on_permission(event)
        while not approval.answered.wait(0.3):
            readable, _, _ = select.select([self.connection], [], [], 0)
            if readable and not self.connection.recv(1):
                self.server.approvals.drop(approval)  # answered on screen, or timed out
                return
        self.wfile.write(json.dumps({"allowed": approval.allowed}).encode() + b"\n")


class HookServer(socketserver.ThreadingUnixStreamServer):
    daemon_threads = True

    def __init__(self, approvals, on_permission, on_finished, screen=None):
        if is_running():
            raise RuntimeError("Claude Voice is already running")
        SOCKET.parent.mkdir(exist_ok=True)
        SOCKET.unlink(missing_ok=True)
        super().__init__(str(SOCKET), Handler)
        SOCKET.chmod(0o600)
        self.approvals = approvals
        self.on_permission = on_permission
        self.on_finished = on_finished
        self.screen = screen

    def start(self):
        threading.Thread(target=self.serve_forever, daemon=True).start()

    def close(self):
        self.shutdown()
        self.server_close()
        SOCKET.unlink(missing_ok=True)
