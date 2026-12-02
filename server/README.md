# Astroship server stub

The open-source FastAPI backend of the v2028.0 plan (SYSA-005 / ELEC-009): cross-platform play, analytics and
anti-cheat on a Linux VPS. This folder is only the stub: one `/health` endpoint, no data, no deployment.

```bash
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt httpx pytest
pytest                              # 2 tests
uvicorn main:app --port 8080        # then: curl localhost:8080/health
```

The iOS app never calls it while `FeatureFlags.backendEnabled` is `false`, which it is. To try it from the app, set the
flag to `true` in a local build and give `BackendConfiguration` the server URL (see `Services/Backend.swift`).
`/health` returns `{"status": "ok", "version": "0.1.0"}`, the exact shape `BackendHealth` decodes.
