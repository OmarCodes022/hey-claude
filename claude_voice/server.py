"""Listens for the hooks that Claude sessions run, over a socket only this user can open."""
import json
import select
import socketserver
import threading

from .config import SOCKET


class Handler(socketserver.StreamRequestHandler):
    def handle(self):
        event = json.loads(self.rfile.readline())
        if event.get("hook_event_name") == "Stop":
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

    def __init__(self, approvals, on_permission, on_finished):
        SOCKET.parent.mkdir(exist_ok=True)
        SOCKET.unlink(missing_ok=True)
        super().__init__(str(SOCKET), Handler)
        SOCKET.chmod(0o600)
        self.approvals = approvals
        self.on_permission = on_permission
        self.on_finished = on_finished

    def start(self):
        threading.Thread(target=self.serve_forever, daemon=True).start()

    def close(self):
        self.shutdown()
        self.server_close()
        SOCKET.unlink(missing_ok=True)
