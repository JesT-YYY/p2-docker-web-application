# p2-docker-web-application

A small 3-tier web app (nginx → Python/Flask → Redis) run with Docker Compose,
built to show how I build, ship, test and operate containers like an SRE.

## Architecture

```
curl / browser
     │ :8080
┌────▼─────┐     ┌───────────┐     ┌───────────┐
│  nginx   │────▶│  counter  │────▶│   redis   │──▶ volume: redisdata
│  64 MB   │     │  128 MB   │     │  128 MB   │
└──────────┘     └───────────┘     └───────────┘
   only nginx is exposed · all services: healthcheck, restart, memory limit, log rotation
```

- **nginx**: reverse proxy, the only public entry point. Re-resolves `counter` via Docker DNS every 10s, so a recreated app container does not cause stale-IP 502s.
- **counter**: Flask app that counts visits in Redis. `/health` returns 503 when Redis is down. Runs as non-root (uid 10001), handles SIGTERM.
- **redis**: data store with AOF persistence on a named volume.

## Run

```bash
docker run -d --name registry --restart unless-stopped -p 5000:5000 registry:3   # local registry
./scripts/build-push.sh       # build → syntax check → scan (Trivy) → push, version from .env
docker compose up -d --wait
./scripts/smoke-test.sh
```

## Image

| | Previous image (2.0) | This project (3.0.x) |
|---|---|---|
| Build | single stage, pip included | multi-stage, pip removed from final image |
| Size | 206 MB | 199 MB |
| HIGH / CRITICAL (Debian base) | 54 / 0 | 54 / 0 |
| HIGH / CRITICAL (Python) | 5 / 0 (msgpack, vendored in pip) | none |

Hypothesis → fix → proof: the 5 HIGH findings in `msgpack` were not in my
requirements. I suspected they came with pip, removed pip from the runtime
image, and the rescan confirmed the Python findings disappeared. The 54 Debian
findings come from the `python:3.13-slim` base; only 1 has a fix available.

`build-push.sh` refuses to overwrite an existing tag, refuses to push code that
does not parse, and refuses to push if Trivy finds any CRITICAL vulnerability.

## Failure tests (`./scripts/chaos-test.sh`)

| Scenario | What users see | Detected in | Recovered in | Data lost? |
|---|---|---|---|---|
| Redis stopped | home 500 after waiting 5.4 s | 20–31 s (unhealthy) | 5 s after Redis returns | no (visits 19 → 20) |
| App crash (`/crash`) | 502 from nginx | restart count +1 | 7 s | no |

Detection time depends on where the outage lands in the 5 s check interval,
and each failing check takes about 2 s, so the real cycle is about 7 s.
My first version of the script reported 4 s because it started the timer at
the wrong point; I fixed it to measure from the moment of failure and print
timestamps so every number can be checked.

## Incident: two bad releases (3.0.1, 3.0.2)

| Version | What happened | Caught by | Recovery |
|---|---|---|---|
| 3.0.1 | `sed 's/host=/served-by=/'` also changed `host=` in the Redis client config → SyntaxError | smoke test after deploy (502) | rollback to 3.0.0 in 9.6 s, no data lost |
| 3.0.2 | fix was incomplete, a third `host=` on line 47 was still broken | smoke test after deploy (502) | rollback to 3.0.0 |
| 3.0.3 | first attempt blocked before push by the new syntax check | `build-push.sh` step 2.5 | — |
| 3.0.3 | fixed, released | smoke test pass | — |

What went well: `depends_on: service_healthy` kept nginx from routing to the broken
app, the smoke test failed loudly, rollback took one line in `.env`.
What I changed: added a syntax check before push, so this class of bug never
reaches the registry again. Lesson: read all the evidence (`grep` showed 3 lines)
before applying a fix.

## What I learned

- Healthchecks only matter if the dependency chain uses them (`service_healthy`).
- Measure from the moment of failure, and keep timestamps so numbers can be verified.
- A scanner checks for known vulnerabilities, not whether the code runs: both gates are needed.
- Tags can be overwritten; never reuse a released version.
