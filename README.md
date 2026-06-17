# cpragbot — Self-hosted RAG bots on a Mac mini

Run [Skald](https://github.com/skaldlabs/skald) (open-source RAG) entirely on
an Apple Silicon Mac mini, exposed to the internet over a free Cloudflare
tunnel, with local file storage, nightly backups, and a login-protected admin.
This is the exact setup The Concrete Protector uses to replace Skald Cloud and
power its WordPress chat bots and meeting/call-transcript bots.

**What you get**
- Skald API at `https://skald.<yourdomain>` (what your apps/bots call)
- Login-protected admin UI at `https://bots.<yourdomain>` (Cloudflare Access)
- Voyage embeddings + OpenRouter/OpenAI for chat; docling for PDF extraction
- Local MinIO for uploaded files (no cloud storage bill)
- Survives reboots; nightly Postgres + file backups to iCloud

**Repo layout**
```
docs/    step-by-step guides (start at 01)
patches/ the fixes that make it actually work (see docs/05)
scripts/ backup + bulk-ingest helpers
launchagents/ macOS boot-persistence templates
.env.example  copy to skald/.env and fill in your keys
```

> Read `docs/05-gotchas-and-fixes.md` before you start — it lists the
> non-obvious breakages and the patch each one needs.

---

## Prerequisites
- Apple Silicon Mac mini (tested M4 / 24GB). ~5GB RAM for the stack.
- A domain on **Cloudflare DNS** (free plan fine).
- Homebrew.
- API keys: Voyage (voyageai.com) + OpenRouter (openrouter.ai) or OpenAI.
  Voyage's free tier is 200M tokens; add a card to lift rate limits.

---

## 1. Install runtime + clone Skald
```sh
brew install orbstack cloudflared
open -a OrbStack            # then enable "Start at login": orb config set app.start_at_login true
mkdir -p ~/srv && cd ~/srv
git clone https://github.com/skaldlabs/skald
```

## 2. Configure
```sh
cp /path/to/cpragbot/.env.example ~/srv/skald/.env
# edit ~/srv/skald/.env — fill in keys; generate secrets:
#   openssl rand -hex 32   # SECRET_KEY
#   openssl rand -hex 16   # AWS_SECRET_ACCESS_KEY (MinIO)
```
Copy the override compose file (adds MinIO + restart policies + the docling
patch mount) into the skald repo:
```sh
cp /path/to/cpragbot/patches/docker-compose.override.yml ~/srv/skald/
mkdir -p ~/srv/skald/patches
cp /path/to/cpragbot/patches/docling_core_file.py ~/srv/skald/patches/
```

## 3. Apply the source patches
```sh
cd ~/srv/skald
git apply /path/to/cpragbot/patches/backend-source.patch
```
This patches `backend/Dockerfile` (pnpm build flag) and the memo-processing
worker (batched embeddings). See `docs/05` for what/why.

## 4. Build + start
```sh
cd ~/srv/skald
docker compose --profile local build
docker compose --profile local up -d
# create the MinIO bucket once:
export $(grep -E '^AWS_(ACCESS|SECRET)' .env | xargs)
docker exec skald-minio-1 mc alias set local http://localhost:9000 "$AWS_ACCESS_KEY_ID" "$AWS_SECRET_ACCESS_KEY"
docker exec skald-minio-1 mc mb --ignore-existing local/skald-files
```
- UI: http://localhost:3000 — create org, projects (1 project = 1 bot), copy API keys
- API: http://localhost:8080

## 5. Cloudflare tunnel
Follow `docs/02-cloudflare-tunnel.md`. Quick path (dashboard-managed tunnel —
more reliable than `cloudflared tunnel login` on macOS): Cloudflare One →
Networks → Connectors → create tunnel "skald", copy its token to
`~/.cloudflared/tunnel-token.txt`, then add **published application routes**:
- `skald.<yourdomain>`  path `*`     → `http://localhost:8080`  (API for bots)

Make it boot-persistent with `launchagents/com.example.cloudflared-skald.plist`.

## 6. Boot persistence + backups
```sh
sudo pmset -a sleep 0 displaysleep 10 autorestart 1 womp 1
# System Settings → Users & Groups → enable automatic login
# System Settings → General → Software Update → turn OFF auto-install
cp /path/to/cpragbot/scripts/backup-skald.sh ~/srv/ && chmod +x ~/srv/backup-skald.sh
# install the nightly LaunchAgent (edit YOURUSER paths first):
cp /path/to/cpragbot/launchagents/com.example.skald-backup.plist ~/Library/LaunchAgents/
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.example.skald-backup.plist
```

## 7. (Optional) Login-protected remote admin
To reach the admin UI off the mini without exposing it open to the world:
1. Rebuild the UI with the public host baked in — add a `ui` service override
   with build arg `VITE_API_HOST=https://bots.<yourdomain>` (see the `ui`
   block pattern you'll add to `docker-compose.override.yml`), set
   `FRONTEND_URL`/`APP_HOST` in `.env` to the same, rebuild `ui` + `api`.
2. Tunnel routes (UI and API share the hostname, path-routed):
   - `bots.<yourdomain>` path `^/api` → `http://localhost:8080`
   - `bots.<yourdomain>` path `*`     → `http://localhost:3000`
3. Cloudflare One → Access → Applications → add self-hosted app for
   `bots.<yourdomain>` with a policy allowing `Emails ending in
   @<yourdomain>`. Now that host requires an email PIN login; the API host
   stays open for bots.

## 8. WordPress / app integration
If you drive a WP plugin (or any client) that called Skald Cloud, repoint it at
`https://skald.<yourdomain>/api/v1/chat` and use the new per-project keys.
`docs/patch-tcp-tech-bot.md` is the concrete example (constant-based URL swap).

## Bulk ingest
```sh
SKALD_API_KEY=sk-proj-... SKALD_API_BASE=https://skald.<yourdomain> \
  python3 scripts/ingest.py ./folder-of-txt-and-md/
```

## Restore from backup
```sh
gunzip -c skald-YYYYMMDD-HHMMSS.sql.gz | docker exec -i skald-db-1 psql -U postgres
```

---

## Cost notes
Embeddings are the only metered cost. Voyage gives 200M free tokens for
series-3 models; transcripts are ~10K tokens/call, so daily call/meeting
ingestion is trivial. A full re-ingest of a large PDF library is a few dollars
worst case at ~$0.18/M. Chat queries embed only the question (negligible).

## Credits
Built on [Skald](https://github.com/skaldlabs/skald) (MIT). Patches in this
repo target the June 2026 main branch; upstream may have since fixed some.
