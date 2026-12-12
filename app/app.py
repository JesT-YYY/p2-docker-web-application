import os
import signal
import socket
import sys

import redis
from flask import Flask

VERSION = os.environ.get("APP_VERSION", "dev")
app = Flask(__name__)
r = redis.Redis(
    host=os.environ.get("REDIS_HOST", "redis"),
    port=6379,
    socket_connect_timeout=2,
    socket_timeout=2,
)


@app.get("/")
def index():
    count = r.hincrby("visits", "total", 1)
    return f"visits={count} | {VERSION} | from-jenkins | served-by={socket.gethostname()}\n"


@app.get("/health")
def health():
    try:
        r.ping()
        return "ok\n"
    except redis.RedisError as e:
        return f"redis down: {e.__class__.__name__}\n", 503


@app.get("/crash")
def crash():
    print("crashing on purpose", flush=True)
    os._exit(1)


def handle_sigterm(signum, frame):
    print("got SIGTERM, shutting down", flush=True)
    sys.exit(0)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, handle_sigterm)
    app.run(host="0.0.0.0", port=5000)
