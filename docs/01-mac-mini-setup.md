# 01 — Mac Mini Setup (M4, 24GB)

## 1. Install OrbStack (Docker runtime)

Lighter/faster than Docker Desktop on Apple Silicon.

```sh
brew install orbstack
```

Open OrbStack once, then in its settings enable **"Start at login"**.
Give it at least 8GB memory (Settings → Resources) — plenty for Skald's stack.

## 2. Clone and configure Skald

```sh
mkdir -p ~/srv && cd ~/srv
git clone https://github.com/skaldlabs/skald
cd skald
```

Create `.env`:

```sh
# Minimum (works, but reranking is slower via LLM):
OPENAI_API_KEY=sk-...

# Recommended (what Skald Cloud itself used — better + faster embeddings/reranking):
VOYAGE_API_KEY=pa-...
EMBEDDING_PROVIDER=voyage

# LLM provider for chat responses (default openai; anthropic/groq also supported)
LLM_PROVIDER=openai
```

Get a Voyage key at https://www.voyageai.com (cheap, recommended by Skald team).

**Warning:** pick the embedding provider BEFORE ingesting. Changing it later
invalidates all ingested memos and forces a full re-ingest.

### Optional: PDF/document extraction

If you'll upload PDFs (manuals) rather than plain text, you need either:

- `DATALAB_API_KEY=...` (from https://datalab.to — best quality), **or**
- `DOCUMENT_EXTRACTION_PROVIDER=docling` and run compose with the `local`
  profile (free, runs on the mini — fine for your use)

Plus S3-compatible storage for the files themselves:

```sh
AWS_REGION=...
AWS_ACCESS_KEY_ID=...
AWS_SECRET_ACCESS_KEY=...
S3_BUCKET_NAME=...
```

(Cloudflare R2 works as S3-compatible and has a free tier.)

If you only ingest text via the API (Plaud transcripts, pasted manual text),
you can skip this section entirely.

## 3. Start it

```sh
cd ~/srv/skald
docker-compose up -d
```

- UI: http://localhost:3000 — create your org, projects, get API keys
- API: http://localhost:8000

For production hardening (the repo also has `docker-compose.selfhosted.yml`),
follow https://docs.useskald.com/docs/self-host/production — and ping their
Slack; they explicitly offer to help self-hosters get deployed.

## 4. Smoke test

```sh
# After creating a project + API key in the UI:
curl http://localhost:8000/api/v1/memo \
  -H "Authorization: Bearer YOUR_PROJECT_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"title":"Test","content":"The Concrete Protector makes decorative concrete coatings."}'

# wait ~30s for processing, then:
curl http://localhost:8000/api/v1/chat \
  -H "Authorization: Bearer YOUR_PROJECT_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"query":"What does The Concrete Protector make?","stream":false}'
```

## 5. Make the mini survive reboots/outages

```sh
# Never sleep, auto-restart after power failure:
sudo pmset -a sleep 0 displaysleep 10 autorestart 1 womp 1
```

- System Settings → Users & Groups → enable **automatic login** for your user
  (so OrbStack + containers come back up unattended after a reboot)
- OrbStack: "Start at login" ON
- Containers: docker-compose default restart policy resumes them when the
  Docker engine starts. Verify after a test reboot with `docker ps`.
- macOS auto-updates: System Settings → General → Software Update → turn OFF
  automatic install of macOS updates (do them manually during quiet hours)

## 6. Test the full loop

Reboot the mini. Without logging in to do anything, confirm from another
machine that the API answers through the tunnel (see file 02).
