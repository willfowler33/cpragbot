#!/usr/bin/env python3
"""Re-ingest .txt/.md files into a Skald project.
Usage: SKALD_API_KEY=sk-proj-... python3 ingest.py ./folder/
Optionally: SKALD_API_BASE=http://localhost:8080 (default: tunnel URL)
"""
import os, sys, requests

API_BASE = os.environ.get("SKALD_API_BASE", "https://skald.theconcreteprotector.com")
API_KEY = os.environ["SKALD_API_KEY"]   # project-scoped key
FOLDER = sys.argv[1]

for fn in sorted(os.listdir(FOLDER)):
    if not fn.endswith((".txt", ".md")):
        continue
    path = os.path.join(FOLDER, fn)
    with open(path, encoding="utf-8") as f:
        content = f.read()
    r = requests.post(
        f"{API_BASE}/api/v1/memo",
        headers={"Authorization": f"Bearer {API_KEY}"},
        json={
            "title": os.path.splitext(fn)[0][:255],
            "content": content,
            "reference_id": fn,
            "source": "reingest-2026",
        },
        timeout=60,
    )
    print(fn, r.status_code, r.text[:200])
