# Task: Point tcp-tech-bot plugin at self-hosted Skald

Repo: `willfowler33/tcptechbotfullscreen` (WordPress plugin)

## Context

Skald Cloud (`api.useskald.com`) is shutting down. It has been replaced by a
self-hosted Skald instance at **`https://skald.theconcreteprotector.com`**.
The API is identical (`POST /api/v1/chat`, Bearer auth) — only the base URL
changes. Request/response formats, streaming, and `project_id` behavior are
unchanged, so no other logic needs modification.

## Required changes

### 1. `tcp-tech-bot.php` — swap the API base URL (2 occurrences)

There are exactly two places (around lines 1053 and 1336) with:

```php
$url = "https://api.useskald.com/api/v1/chat";
```

Do NOT just find-and-replace the string. Instead, define a constant once near
the top of the file (immediately after the plugin header comment block):

```php
if (!defined('TCP_SKALD_API_BASE')) {
    define('TCP_SKALD_API_BASE', 'https://skald.theconcreteprotector.com');
}
```

Then change both occurrences to:

```php
$url = TCP_SKALD_API_BASE . "/api/v1/chat";
```

The `if (!defined(...))` guard matters: it lets the constant be overridden
per-site in `wp-config.php` if the backend ever moves again.

### 2. `js/chat-widget.js` (~line 104) and `js/chat-fullscreen.js` (~line 429) — URL scrubbing

Both files strip Skald cloud URLs from bot responses so internal memo links
never leak into chat:

```js
cleanContent = cleanContent.replace(/https?:\/\/(app\.)?useskald\.com\/[^\s]*/g, '');
```

Keep that line (old links may still appear in ingested content) and add a
second replace directly after it, in BOTH files:

```js
cleanContent = cleanContent.replace(/https?:\/\/skald\.theconcreteprotector\.com\/[^\s]*/g, '');
```

### 3. Nothing else

- Per-bot API keys and system prompts are stored in WP admin settings, not in
  code — they will be updated by hand in the plugin's bot settings pages.
- `project_id` handling is unchanged (new keys are project-scoped).
- Do not touch auth headers, payload shape, or streaming handling.

## Verification

1. `grep -rn "useskald" .` — after the patch, the only remaining matches
   should be the two JS scrub lines (and possibly comments). No PHP code
   should call `api.useskald.com` anymore.
2. `grep -n "TCP_SKALD_API_BASE" tcp-tech-bot.php` — expect 3 matches:
   the define + two usages.
3. `php -l tcp-tech-bot.php` — must pass.
4. Manual test after deploy: open a bot chat page, ask a question covered by
   that bot's docs, confirm answer + references render. On failure the plugin
   surfaces the raw API error: auth error = bad key, 404 = wrong URL,
   empty answer = project has no memos.

## Notes for the new backend

- New endpoint requires the NEW project API keys from the self-hosted
  instance (each bot gets its own project key, entered in WP admin).
- The self-hosted API answers `{"error":"Unauthorized"}` without a valid
  Bearer key — useful as a connectivity check:
  `curl -X POST https://skald.theconcreteprotector.com/api/v1/chat` → 401-style
  JSON means routing works.
