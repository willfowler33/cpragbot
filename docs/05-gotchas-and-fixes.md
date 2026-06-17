# 05 — Gotchas & Fixes (things that bit us, and the patches)

These are real issues hit deploying Skald self-hosted on an M4 Mac mini in
June 2026 against the then-current `skaldlabs/skald` main branch. Each has a
fix applied in `patches/`. If upstream has fixed these, you may not need them.

## A. API/UI ports changed from the migration pack
The repo now serves the **API on 8080** (not 8000) and the **UI on 3000**.
All tunnel routes and curl tests below use 8080 for the API.

## B. pnpm 10 blocks build scripts → image build fails
`pnpm install --frozen-lockfile` aborts with `ERR_PNPM_IGNORED_BUILDS`
(esbuild). Fix: add `--dangerously-allow-all-builds` to both install lines in
`backend/Dockerfile`. See `patches/backend-source.patch`.

## C. MinIO bucket not found on upload (`NoSuchBucket` / SSRF-style 404)
The AWS SDK uses virtual-host-style URLs (`bucket.minio:9000`). Plain MinIO
doesn't resolve those. Fix: set `MINIO_DOMAIN: minio` on the minio service and
add the `skald-files.minio` network alias. Already in
`patches/docker-compose.override.yml`. Create the bucket once:
`docker exec skald-minio-1 mc alias set local http://localhost:9000 "$AWS_ACCESS_KEY_ID" "$AWS_SECRET_ACCESS_KEY" && docker exec skald-minio-1 mc mb --ignore-existing local/skald-files`

## D. Ingest fails: "Organization subscription not found"
The memo-processing worker runs Stripe checks unless told it's self-hosted.
Fix: `IS_SELF_HOSTED_DEPLOY=true` in `.env` (the worker reads it from env_file).

## E. docling rejects internal MinIO URLs ("URL is not allowed")
`docling_core`'s `_is_safe_url()` blocks private-IP/hostname targets (SSRF
guard) with no opt-out, so docling can't fetch the presigned MinIO URL.
Fix: `patches/docling_core_file.py` is a drop-in replacement mounted read-only
over the library file (see the `docling-serve` volume in the compose override).
It allows ONLY the `minio` / `skald-files.minio` hosts and still blocks
everything else (loopback, link-local, etc.).

## F. Embedding 429s on large PDFs (and runaway token burn)
The worker fired every chunk at the embedding provider simultaneously
(`Promise.all` over all chunks). Big PDFs blow past the provider's
requests-per-minute limit, fail, and the failed memo is re-queued and
re-embedded from scratch — which can burn 4–5x the real token count in a
retry storm. Fix in `patches/backend-source.patch`: embed in bounded batches
(`EMBEDDING_CONCURRENCY`, default 25) with ~1s/batch pacing.

Operational note: if a memo gets deleted in the UI while "processing", its
job becomes a poison message that loops forever. Clear it with:
`docker stop skald-memo-processing-server-1 && docker exec skald-rabbitmq-1 rabbitmqctl purge_queue process_memo && docker start skald-memo-processing-server-1`

## G. Public admin UI
The UI is compiled with the API host baked in at build time
(`VITE_API_HOST`). To serve admin remotely you must rebuild the UI with the
public hostname and route UI + API on the SAME hostname (path-based) so
requests stay same-origin. Put Cloudflare Access in front. See README §7.
After doing this, use the public hostname everywhere — the old
`localhost:3000` page loads but its API calls fail.
