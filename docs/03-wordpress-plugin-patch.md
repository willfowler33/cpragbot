# 03 — Patch the tcp-tech-bot WordPress Plugin

Repo: https://github.com/willfowler33/tcptechbotfullscreen
The plugin calls Skald in exactly TWO places — both in `tcp-tech-bot.php`.
Request/response format is identical on self-hosted Skald, so nothing else
changes.

## Required edits

In `tcp-tech-bot.php` there are two occurrences (around lines 1053 and 1336):

```php
$url = "https://api.useskald.com/api/v1/chat";
```

Change both to:

```php
$url = "https://skald.theconcreteprotector.com/api/v1/chat";
```

### Better: make it a constant (one-line future changes)

Near the top of `tcp-tech-bot.php` (after the plugin header):

```php
if (!defined('TCP_SKALD_API_BASE')) {
    define('TCP_SKALD_API_BASE', 'https://skald.theconcreteprotector.com');
}
```

Then both occurrences become:

```php
$url = TCP_SKALD_API_BASE . "/api/v1/chat";
```

If you ever move from the mini to a VPS, you change one line (or override the
constant in wp-config.php per site).

## Update per-bot API keys

Self-hosted Skald issues NEW project API keys. In WP admin (the plugin's bot
settings), for each bot:

1. Create the matching project in the self-hosted UI (http://mini:3000)
2. Copy its API key
3. Paste into that bot's **Skald API Key** field
4. Re-enter the bot's **system prompt** (copy from cloud platform before
   shutdown — the plugin sends it per-request, so if it's stored in WP you're
   already fine)
5. `project_id`: the plugin sends it if set — update to the new project's ID,
   or leave blank if each bot uses its own key (key already scopes to project)

## Cosmetic (optional)

`js/chat-widget.js` (~line 104) and `js/chat-fullscreen.js` (~line 429) strip
`useskald.com` URLs from responses:

```js
cleanContent = cleanContent.replace(/https?:\/\/(app\.)?useskald\.com\/[^\s]*/g, '');
```

Add a second replace for your new domain so internal memo links never leak
into chat:

```js
cleanContent = cleanContent.replace(/https?:\/\/skald\.theconcreteprotector\.com\/[^\s]*/g, '');
```

## Test per bot

1. Open the chat page, ask a question covered by that bot's docs
2. Confirm answer + references render
3. Check WP error log if it fails — the plugin surfaces the raw API error
   ("API request failed: ..."), which tells you whether it's auth (bad key),
   404 (wrong URL), or empty knowledge (no memos ingested yet)
