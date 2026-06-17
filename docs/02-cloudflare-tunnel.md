# 02 — Cloudflare Tunnel (public HTTPS, no port forwarding)

Goal: `https://skald.theconcreteprotector.com` → Mac mini port 8000.
The mini dials OUT to Cloudflare, so dynamic IP / router config / SSL certs
are all non-issues. Free.

Prereq: the domain you use must be on Cloudflare DNS (free plan fine).
Any domain you control works — adjust the hostname below.

## 1. Install + authenticate

```sh
brew install cloudflared
cloudflared tunnel login        # opens browser, pick the domain
```

## 2. Create the tunnel

```sh
cloudflared tunnel create skald
# note the Tunnel UUID it prints
cloudflared tunnel route dns skald skald.theconcreteprotector.com
```

## 3. Config file

`~/.cloudflared/config.yml`:

```yaml
tunnel: <TUNNEL-UUID>
credentials-file: /Users/<your-user>/.cloudflared/<TUNNEL-UUID>.json

ingress:
  - hostname: skald.theconcreteprotector.com
    service: http://localhost:8000
  # Optional: expose the admin UI too (consider Cloudflare Access in front of it)
  # - hostname: skald-admin.theconcreteprotector.com
  #   service: http://localhost:3000
  - service: http_status:404
```

## 4. Run as a service (starts on boot)

```sh
sudo cloudflared service install
```

This installs a LaunchDaemon — it runs at boot even before user login.

## 5. Verify from anywhere

```sh
curl https://skald.theconcreteprotector.com/api/v1/chat \
  -H "Authorization: Bearer YOUR_PROJECT_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"query":"test","stream":false}'
```

## Security notes

- The Skald API requires Bearer keys, so exposing port 8000 via tunnel is OK.
- Do NOT publicly expose the UI (port 3000) without protection — either skip
  exposing it (just use it on the mini / via Tailscale) or put Cloudflare
  Access (free for small teams) in front of the admin hostname.
- Optional extra: a Cloudflare WAF rule limiting the API hostname to POST
  /api/v1/* paths.
