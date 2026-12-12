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

## CI/CD with Jenkins (P3)

Every push is built and tested by a Jenkins **Multibranch Pipeline** defined in [`Jenkinsfile`](Jenkinsfile). Every branch goes through Build, Scan and Pretest. Only `main` is pushed to the registry and deployed.

| Stage | Script | Stops the pipeline when | Runs on |
|---|---|---|---|
| Version | `scripts/version.sh` | – | all branches |
| Build | `scripts/build.sh` | the tag already exists in the registry, or `app.py` has a syntax error | all branches |
| Scan | `scripts/scan.sh` | Trivy finds a CRITICAL CVE (HIGH + CRITICAL report archived as `reports/trivy.txt`) | all branches |
| Pretest | `scripts/pretest.sh` | the new image, started from the same `compose.yaml` (same memory limit and healthcheck) in a separate project with seeded data, is not healthy, returns the wrong page or version, or does not answer 503 within 60 s (or dies) when Redis stops responding | all branches |
| Push | `scripts/push.sh` | – | `main` |
| Deploy | `scripts/deploy.sh` | deploy or smoke test fails, then **rolls back automatically** to the version users had before | `main` |

- Versions are `b<build>-<commit>` on `main` (e.g. `b7-a812b7f`) and `<branch>-b<build>-<commit>` on other branches, so every image maps to one commit and no tag is ever reused.
- Jenkins runs on the same VM (port 8081, one executor). The VM is behind NAT and cannot receive GitHub webhooks, so Jenkins scans the repository every minute. The branch source is plain **Git**, not the GitHub source: anonymous GitHub API calls are limited to about 60 per hour, and with a one-minute scan the first setup made builds wait about 13 minutes for quota.
- `scripts/build-push.sh` runs the same gates by hand if Jenkins is down.

### Measured

| What | Result |
|---|---|
| push to `main` → users on the new version | 2 min 7 s (47 s before Pretest and the second scan existed) |
| commit that crashes on startup (`app.run(hostname=...)`), pushed to a branch | stopped at Pretest about 7 s after the test container started, `main` untouched |
| data bug merged to `main` | users saw errors for about 8 s, then automatic rollback to `b3-4417ab6` |
| the same data bug after the Pretest fix, on a branch | stopped at Pretest, users saw no errors |

### Incident drill: passes on an empty database, fails on real data

- **Change:** `INCR visits` became `HINCRBY visits total 1` (commit `99df887`).
- **What happened:** the branch build was green, so it was merged. In production every request returned 500 (`WRONGTYPE`), because production already stores `visits` as a number.
- **Timeline:** 01:14:16 deploy of `b5-4751c18` starts; users get 502, then 500. 01:14:23 smoke test fails and `deploy.sh` starts the rollback. About 01:14:24 users get 200 again. 01:14:29 rollback to `b3-4417ab6` confirmed by the smoke test.
- **Impact:** about 8 s of errors, no manual action, no data lost. The build stayed red because the new version never reached users.
- **Why Pretest missed it:** Pretest started from an empty Redis.
- **Fix:** bug reverted (`f29c263`). Pretest now seeds the same data shape as production (`SET visits 100`, commit `44ed567`). The same change on a branch then stopped at Pretest with `WRONGTYPE` (`b3a0ec4`).
- **Also found:** the Pretest check "Redis stops responding" was flaky at first. redis-py 6+ retries failed commands 3 times by default with random (jittered) exponential backoff, so `/health` took about 25–28 s to return 503 on the VM, and the check waited only 5 s. Pretest now freezes Redis with `docker pause` and waits up to 60 s (`4751c18`, `a812b7f`).

### Still open

- A data format change needs a migration plan. Rollback restores the image only, not `compose.yaml` or the data.
- `/health` should fail fast instead of waiting for redis-py retries.
- One `counter` container: every deploy has about 1 s of 502 while it is replaced.
- Jenkins and the app share a 2-vCPU VM: during a build, responses slowed to 4–5 s.
- The `jenkins` user is in the `docker` group, which is root-equivalent on this VM.
- Trivy reports 56 HIGH CVEs in the Debian base image (0 CRITICAL). Some are already fixed upstream, so a rebuild on a newer `python:3.13-slim` should remove them.
