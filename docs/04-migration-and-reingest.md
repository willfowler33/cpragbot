# 04 — Migration, Re-ingest, and the Plaud Pipeline

## Getting your data out of Skald Cloud

The public API has GET-by-ID but **no list-all-memos endpoint**, so:

1. **Best:** ask on the Skald community Slack for an export of your projects.
   2-person team, they help self-hosters — likely they'll hand you a dump that
   can be imported/re-pushed.
2. **Fallback:** re-ingest from your original sources (manuals/PDFs, Plaud
   transcripts). Since Skald re-chunks/re-embeds on ingest anyway, re-ingesting
   originals gives identical quality.

## Project layout on the self-hosted instance

One project per bot, same as cloud:

- `tcp-tech-bot-<product/line>` — one per public tech bot
- `internal-plaud` — the conversation-recordings bot

Create each in the UI (port 3000) → copy API key + project ID.

## Re-ingest script (text/markdown sources)

`ingest.py` — point it at a folder of .txt/.md files per bot:

```python
import os, sys, requests

API_BASE = "https://skald.theconcreteprotector.com"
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
            "reference_id": fn,        # idempotent re-runs: PATCH by reference_id instead if exists
            "source": "reingest-2026",
        },
        timeout=60,
    )
    print(fn, r.status_code, r.text[:200])
```

```sh
SKALD_API_KEY=sk-proj-... python3 ingest.py ./manuals-product-x/
```

For PDFs: either set up document extraction (see file 01) and upload via the
UI, or pre-convert PDFs to markdown/text and push with the script above
(pre-converting is simpler and gives you reviewable source files).

There are also official SDKs (Python `skald-sdk`, Node `@skald-labs/skald-node`,
PHP `skald/skald-php`) and a CLI (`@skald-labs/cli`) if you prefer.

## Plaud pipeline

Wherever your Plaud → Skald push lives (script/Zapier/Make/etc.), change:

- Base URL: `https://api.useskald.com` → `https://skald.theconcreteprotector.com`
- API key → new `internal-plaud` project key

Payload stays the same (`POST /api/v1/memo` with title/content/metadata/tags).
Tip: pass the Plaud recording ID as `reference_id` so you can update/dedupe.

## Backups (see backup-skald.sh)

Everything lives in Postgres on the mini. Nightly `pg_dump` = full backup of
all bots' knowledge. To schedule:

```sh
chmod +x backup-skald.sh
crontab -e
# nightly at 2am:
0 2 * * * /Users/<you>/srv/backup-skald.sh >> /Users/<you>/srv/backup.log 2>&1
```

Point `BACKUP_DIR` at an iCloud/Google Drive-synced folder (or rclone to R2/S3)
so backups leave the machine. Restoring to any VPS later = restore the dump +
same docker-compose — that's your "get something steadier over time" path.

**Caveat:** memos are tied to the embedding provider used at ingest. Keep the
same `EMBEDDING_PROVIDER` when restoring, or you must re-ingest.
