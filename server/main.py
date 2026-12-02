"""Astroship server stub (SYSA-005, ELEC-009, v2028.0).

A minimal open-source FastAPI app with a health endpoint. It is NOT deployed and the iOS client keeps the backend
feature flag OFF (Astroship-Apple-Apps/Services/Backend.swift, FeatureFlags.backendEnabled = False). Nothing here
stores data, takes a login or talks to Game Center. Real endpoints (match sync, analytics, anti-cheat) are v2028.0 work.
"""
from fastapi import FastAPI

VERSION = "0.1.0"

app = FastAPI(title="Astroship server stub", version=VERSION)


@app.get("/health")
def health() -> dict[str, str]:
    """What the client's BackendClient.health() decodes: {"status": "ok", "version": "..."}."""
    return {"status": "ok", "version": VERSION}
