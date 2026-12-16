#!/usr/bin/env python3
"""Fake LSP server for pini.nvim smoke tests.

Speaks Content-Length JSON-RPC on stdio, records every incoming message as
one JSON line in the log file given as argv[1], and answers the minimum set of
requests needed by the plugin smoke test.
"""

import json
import os
import sys
import time

LOG = sys.argv[1]
DELAY_MS = int(sys.argv[2]) if len(sys.argv) > 2 else 0


def read_message():
    headers = {}
    while True:
        line = sys.stdin.buffer.readline()
        if not line:
            return None
        if line in (b"\r\n", b"\n"):
            break
        key, value = line.decode("ascii").split(":", 1)
        headers[key.strip().lower()] = value.strip()
    length = int(headers.get("content-length", "0"))
    body = sys.stdin.buffer.read(length)
    if not body:
        return None
    return json.loads(body.decode("utf-8"))


def write_message(message):
    body = json.dumps(message, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    sys.stdout.buffer.write(b"Content-Length: %d\r\n\r\n" % len(body) + body)
    sys.stdout.buffer.flush()


def log_message(message):
    with open(LOG, "a", encoding="utf-8") as handle:
        handle.write(json.dumps(message, ensure_ascii=False, separators=(",", ":")) + "\n")


def main():
    while True:
        message = read_message()
        if message is None:
            return
        log_message(message)
        method = message.get("method")
        msg_id = message.get("id")
        if method == "initialize":
            result = {
                "capabilities": {
                    "positionEncoding": "utf-8",
                    "textDocumentSync": {"openClose": True, "change": 2, "save": True},
                    "semanticTokensProvider": {
                        "legend": {
                            "tokenTypes": ["keyword", "type", "comment"],
                            "tokenModifiers": ["declaration"],
                        },
                        "full": True,
                        "range": True,
                    },
                },
                "serverInfo": {"name": "pini-lsp", "version": "test"},
            }
            write_message({"jsonrpc": "2.0", "id": msg_id, "result": result})
        elif method == "shutdown":
            write_message({"jsonrpc": "2.0", "id": msg_id, "result": None})
        elif method == "exit":
            return
        elif method == "workspace/executeCommand" and msg_id is not None:
            params = message.get("params") or {}
            if params.get("command") == "pini.rebuildIndex":
                if DELAY_MS > 0:
                    time.sleep(DELAY_MS / 1000.0)
                if os.path.exists(LOG + ".fail"):
                    write_message(
                        {
                            "jsonrpc": "2.0",
                            "id": msg_id,
                            "error": {"code": -32603, "message": "模拟索引失败"},
                        }
                    )
                else:
                    write_message(
                        {
                            "jsonrpc": "2.0",
                            "id": msg_id,
                            "result": {
                                "command": "pini.rebuildIndex",
                                "revision": 3,
                                "units": 2,
                                "symbols": 7,
                                "elapsedMs": 12,
                                "profile": {"totalMs": 12, "cachedUnits": 0, "stages": []},
                            },
                        }
                    )
            else:
                write_message({"jsonrpc": "2.0", "id": msg_id, "result": None})
        elif msg_id is not None:
            if method in ("textDocument/semanticTokens/full", "textDocument/semanticTokens/range"):
                write_message({"jsonrpc": "2.0", "id": msg_id, "result": {"data": []}})
            else:
                write_message({"jsonrpc": "2.0", "id": msg_id, "result": None})


if __name__ == "__main__":
    main()
