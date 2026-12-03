---
type: concept
title: API Consumption Guide for Agents
description: Complete operational guide for autonomous agents consuming Morfeo's social media REST API
tags:
  - api
  - agents
  - facebook
  - twitter
  - x
  - authentication
timestamp: 2026-12-02T00:00:00Z
---

# API Consumption Guide for Agents

This guide defines the expected behavior for an autonomous agent consuming Morfeo's Facebook and X/Twitter API.

## Base URL

Use the public base URL of the deployed Morfeo instance:

```text
https://<morfeo-host>
```

For local development:

```text
http://localhost:6500
```

All endpoints in this guide are relative to that base URL.

## Authentication

Social entry endpoints require the `MOOPIO_EDITORIAL_API_TOKEN` environment variable configured on the Morfeo server.

Send the same secret with every request using one of these headers:

```http
Authorization: Bearer <token>
```

or:

```http
X-API-Key: <token>
```

Do not place the token in URLs, query parameters, logs, prompts, files, or response data.
Never commit or echo the token value.

When both headers are present, `X-API-Key` takes precedence.

### Authentication errors

Missing or invalid credentials return HTTP `401`:

```json
{
  "error": "unauthorized",
  "message": "A valid MOOPIO_EDITORIAL_API_TOKEN is required"
}
```

The agent must stop the request flow, do not retry immediately, and report that the configured server credential is missing or invalid.

## Available endpoints

### Facebook

```text
GET /api/v1/facebook_entries
GET /api/v1/facebook_entries/:id
```

Use the collection endpoint to discover posts. Use the item endpoint only after obtaining a Morfeo internal numeric `id`.

### X/Twitter

Preferred endpoint:

```text
GET /api/v1/x_entries
GET /api/v1/x_entries/:id
```

Canonical route:

```text
GET /api/v1/twitter_posts
GET /api/v1/twitter_posts/:id
```

Compatible alias:

```text
GET /api/v1/twitter_entries
GET /api/v1/twitter_entries/:id
```

The three X/Twitter route families return the same payload and behavior. Prefer `/api/v1/x_entries` for new integrations.

## Collection query parameters

### Shared pagination

| Parameter  | Type    | Default | Rules                      |
| ---------- | ------- | ------: | -------------------------- |
| `page`     | integer |     `1` | Minimum `1`                |
| `per_page` | integer |    `25` | Minimum `1`, maximum `100` |

Example:

```text
/api/v1/facebook_entries?page=2&per_page=100
```

Social post collections contain at most `per_page` items. Invalid numeric values use the default. Page numbering starts at `1`. This pagination rule does not apply to `/api/v1/facebook_pages` or `/api/v1/x_profiles`, which are complete dumps and ignore `page` and `per_page`.

### Date filters

Both Facebook and X/Twitter collections support:

| Parameter | Format             | Meaning                               |
| --------- | ------------------ | ------------------------------------- |
| `from`    | ISO 8601 date-time | Inclusive lower bound for `posted_at` |
| `to`      | ISO 8601 date-time | Inclusive upper bound for `posted_at` |

Examples:

```text
?from=2026-12-01T00:00:00Z&to=2026-12-02T23:59:59Z
```

```text
?from=2026-12-01&to=2026-12-02
```

Bare dates are supported. `from=2026-12-01` starts at 00:00:00 of that day, while `to=2026-12-02` includes the complete end day through 23:59:59.999. For precise windows, prefer RFC 3339 timestamps with timezone information.

If one bound is omitted, the API uses the open end of the range. Invalid date values are not treated as a filter.

### Canonical tag matching

The `tag` filter on social post collections matches the canonical `Tag.name` or a comma-separated entry in `Tag.variations`, case-insensitively.
A matching variation is converted to the canonical tag name before querying posts.

Examples:

- `tag=Santi Peña` does not match the canonical tag `Santiago Peña`.
- `tag=Ciudad del Este` does not match the canonical tag `CDE`.

Agents must obtain canonical names from `GET /api/v1/tags` and reuse those exact names.
Use `/api/v1/tags?q=...` to search canonical names and variations. It is a case-insensitive substring search, unlike the exact social `tag=` resolution.
Do not infer variants beyond the stored variation list.

When using the tag catalog, paginate it separately and save the canonical `name` values.
A tag filter can therefore remain empty for a semantically familiar but non-canonical label.

### Facebook filters

| Parameter  | Type   | Meaning                                     |
| ---------- | ------ | ------------------------------------------- |
| `page_uid` | string | Filter by the Facebook page UID             |
| `tag`      | string | Include posts associated with the named tag |

Example:

```text
/api/v1/facebook_entries?page_uid=123456789&tag=SIN&from=2026-12-01T00:00:00Z
```

### X/Twitter filters

| Parameter     | Type   | Meaning                                     |
| ------------- | ------ | ------------------------------------------- |
| `profile_uid` | string | Filter by the X/Twitter profile UID         |
| `tag`         | string | Include posts associated with the named tag |

Example:

```text
/api/v1/x_entries?profile_uid=987654321&tag=CDE&per_page=50
```

## Catalog pagination and dump behavior

The social catalog contract was redeployed at 18:30 -03:00 on 2026-12-02. The earlier 17:30 -03:00 deploy exposed the catalog routes but returned slow or host-wide latency; consumers should treat 18:30 -03:00 as the verified contract baseline.

`GET /api/v1/facebook_pages`, `GET /api/v1/x_profiles`, and `GET /api/v1/tags` require editorial authentication.

- Facebook pages: `/api/v1/facebook_pages` is a complete dump of the 80-row roster. It ignores `page` and `per_page`; every call returns the full catalog and `meta.count` equals the total returned by that call. Unknown params such as `q` return `422 invalid_parameter`.
- X profiles: `/api/v1/x_profiles` is a complete dump of the 65-row roster. It ignores `page` and `per_page`; every call returns the full catalog and `meta.count` equals the total returned by that call. Unknown params return `422 invalid_parameter`.
- Each Facebook/X catalog row can include `last_post_at`. This field indicates the newest stored post time, not current provider activity. The Facebook catalog can be wider than the active monthly roster: it also includes silent pages.
- Tags: `/api/v1/tags` is paginated. It honors `page` and `per_page` (default `1` and `25`, maximum `100`) and includes `count` plus `total` in `meta`.

Do not paginate FB/X catalogs or assume that `page` or `per_page` narrows them. One call per network is sufficient for a monthly roster update.

## Collection response shape

```json
{
  "data": [],
  "meta": {
    "page": 1,
    "per_page": 25,
    "count": 25
  }
}
```

- `data`: ordered list of posts, newest first.
- `meta.page`: effective one-based page.
- `meta.per_page`: effective page size.
- `meta.count`: number of items returned in this page, not the total number of matching records.

Stop pagination when `meta.count` is less than `meta.per_page`. A final or sparse page can also contain fewer items.

Facebook and X/Twitter post collection metas include `total` only when a bounded `from` or `to` filter is present. Unbounded collections omit `total` to avoid expensive full-table counts. `/tags` always reports `total` for the filtered tag search or the complete tag catalog.

Do not assume that `count == per_page` means a complete dataset until the following page confirms that it is empty.

## Item response shape

```json
{
  "data": {}
}
```

The collection item is compact. `show` responses at `/api/v1/facebook_entries/:id` and `/api/v1/x_entries/:id` additionally return provider/data mirrors.

## Facebook response object

A Facebook item contains:

```json
{
  "id": 123,
  "facebook_post_id": "external-post-id",
  "permalink_url": "https://www.facebook.com/...",
  "message": "Post text",
  "posted_at": "2026-12-02T10:30:00Z",
  "fetched_at": "2026-12-02T11:00:00Z",
  "attachment": {
    "type": "photo",
    "title": null,
    "description": null,
    "url": null,
    "target_url": null,
    "media_src": null,
    "media_width": null,
    "media_height": null,
    "raw": null
  },
  "stats": {
    "reactions": 100,
    "reactions_like": 70,
    "reactions_love": 10,
    "reactions_wow": 5,
    "reactions_haha": 3,
    "reactions_sad": 2,
    "reactions_angry": 1,
    "reactions_thankful": 0,
    "comments": 20,
    "shares": 15,
    "views": 500,
    "total_interactions": 135
  },
  "sentiment": {
    "score": 25.5,
    "label": "positive",
    "positive_pct": 50.0,
    "negative_pct": 10.0,
    "neutral_pct": 40.0,
    "controversy_index": 0.1,
    "emotional_intensity": 70.0
  },
  "payload": {},
  "attributes": {},
  "tags": [],
  "page": {},
  "linked_entry": null
}
```

Field groups:

- `id`: Morfeo record ID used by `show`.
- `facebook_post_id`: provider's external Facebook post ID.
- `attachment`: normalized attachment fields. Collection responses omit `attachment.raw`; show responses include it.
- `stats`: normalized engagement metrics.
- `sentiment`: stored sentiment and controversy analysis.
- `payload` and `attributes`: omitted from collection responses; available in show responses as provider/data mirrors.
- `tags`: complete persisted tag objects associated with the post.
- `page`: compact collection object `{id, uid, name, username, followers}`. Show responses may include the complete page and `site` mirror.
- `linked_entry`: complete persisted Morfeo news entry when the post is linked, otherwise `null`.

Treat `payload` and `attributes` as provider/data mirrors that may evolve. Prefer stable normalized fields (`id`, `facebook_post_id`, `posted_at`, `stats`, `page`) for application logic.

## X/Twitter response object

A X/Twitter item contains:

```json
{
  "id": 456,
  "tweet_id": "external-tweet-id",
  "permalink_url": "https://x.com/user/status/external-tweet-id",
  "text": "Post text",
  "posted_at": "2026-12-02T10:30:00Z",
  "fetched_at": "2026-12-02T11:00:00Z",
  "language": "es",
  "source": null,
  "type": "Tweet",
  "is_retweet": false,
  "is_quote": false,
  "stats": {
    "favorites": 100,
    "retweets": 20,
    "replies": 15,
    "quotes": 5,
    "views": 5000,
    "bookmarks": 3,
    "interactions": 140
  },
  "payload": {},
  "attributes": {},
  "tags": [],
  "profile": {},
  "linked_entry": null
}
```

Field groups:

- `id`: Morfeo record ID used by `show`.
- `tweet_id`: provider's external X/Twitter post ID.
- `permalink_url`: stored URL or URL derived from the profile username and tweet ID.
- `type`: derived display category, for example `Tweet`, `Retweet`, `Quote`, `Video`, `Imagen`, or `Link`.
- `stats.interactions`: sum of favorites, retweets, replies, and quotes.
- `stats`: provider counters normalized to `null` when omitted and `0` only when explicitly reported as zero.
- `payload` and `attributes`: omitted from collection responses; available in show responses as provider/data mirrors.
- `tags`: complete persisted tag objects associated with the post.
- `profile`: compact collection object `{id, uid, name, username, followers, verified}`. Show responses may include the complete profile and `site` mirror.
- `linked_entry`: complete persisted Morfeo news entry when the post is linked, otherwise `null`.

View and bookmark fields may be unavailable or zero depending on provider data coverage. A zero value does not prove an observation; treat it as provider-reported or unknown according to the stored data and do not claim external reach without corroboration.

## Identifier rules

Use identifiers according to their purpose:

- `id`: Morfeo database identifier for API `show`.
- `facebook_post_id`: Facebook provider identifier.
- `tweet_id`: X/Twitter provider identifier.
- `page.uid`: Facebook page provider UID.
- `profile.uid`: X/Twitter profile provider UID.
- `page_id` / `twitter_profile_id`: foreign keys may appear in `attributes`, but are not the preferred public filter keys.
- `entry_id`: links a social post to a Morfeo news entry.

Do not assume that `id` and provider identifiers are interchangeable.

## HTTP status handling

| Status         | Meaning                                        | Agent action                                   |
| -------------- | ---------------------------------------------- | ---------------------------------------------- |
| `200`          | Request succeeded                              | Parse and validate `data`                      |
| `401`          | Missing or invalid API token                   | Stop; verify server environment and secret     |
| `404`          | Morfeo item ID not found                       | Report stale or incorrect ID                   |
| `422` or `400` | Invalid request, if returned by infrastructure | Inspect parameters and log the server response |
| `429`          | Rate limited, if enabled by hosting or proxy   | Honor `Retry-After` and back off               |
| `5xx`          | Server failure                                 | Retry with bounded exponential backoff         |

The social endpoints currently implement explicit `401` and `404` responses. Hosting infrastructure may add additional status behavior.

## Post-deploy smoke gate

A deploy should run one bounded request for Facebook entries, X entries, Facebook pages, X profiles, and tags with a 2-second latency budget. The repository provides `scripts/social_api_smoke.sh`, requiring `MOOPIO_EDITORIAL_API_TOKEN` and accepting the public base URL as its first argument:

```bash
MOOPIO_EDITORIAL_API_TOKEN="$TOKEN" scripts/social_api_smoke.sh https://www.morfeo.com.py
```

The gate fails on non-200 responses or measured latency above 2 seconds. Use rollback or redeploy when the gate fails; catalog and social endpoints share host resources, so the smoke pass must cover all five surfaces.

## Agent workflow

### 1. Authenticate

Verify the API token exists in the agent runtime, but never print it.

### 2. Choose the network

Use `/facebook_entries` for Facebook or `/x_entries` for X/Twitter.

### 3. Apply narrow filters

Prefer bounded date ranges and at least one source or tag filter for large datasets.

### 4. Paginate deterministically

Start at `page=1` and increase the page only after processing the full previous page.

Use `per_page=100` for bulk analysis to reduce requests, but validate memory and downstream limits.

### 5. Deduplicate

Use provider IDs as cross-run deduplication keys:

- Facebook: `facebook_post_id`
- X/Twitter: `tweet_id`

For freshness runs, use `posted_at` as the primary ordering hint and provider ID as the tie-breaker.

### 6. Enrich only when needed

Collection data already includes page/profile and tags. Call `show/:id` only when an item-level workflow requires a fresh single-record lookup.

### 7. Preserve data provenance

Keep normalized fields and raw provider fields when needed. Record when a metric was stored, provider-reported, computed, or unavailable.

## Reproducible request examples

```bash
curl --fail-with-body \
  -H "Authorization: Bearer $MOOPIO_EDITORIAL_API_TOKEN" \
  'https://<morfeo-host>/api/v1/facebook_entries?from=2026-12-01T00:00:00Z&to=2026-12-02T23:59:59Z&page=1&per_page=100'
```

```bash
curl --fail-with-body \
  -H "X-API-Key: $MOOPIO_EDITORIAL_API_TOKEN" \
  'https://<morfeo-host>/api/v1/x_entries?tag=CDE&page=1&per_page=100'
```

```bash
curl --fail-with-body \
  -H "Authorization: Bearer $MOOPIO_EDITORIAL_API_TOKEN" \
  'https://<morfeo-host>/api/v1/facebook_entries/123'
```

The examples assume the shell environment exports `MOOPIO_EDITORIAL_API_TOKEN` without exposing its value.

## Data quality rules

- `posted_at` is the post publication time stored by Morfeo.
- `fetched_at` is the collection time and is not publication time.
- `payload` and `attachments_raw` may contain provider-specific structures.
- `views` and `bookmarks` are `null` when the provider omitted the metric and `0` when the provider reported a real zero. Do not infer reach or engagement from `null` or `0` without this provenance check.
- Valid tag values are crawler codes, not topic words. Discover them from `GET /api/v1/tags`; Facebook/X also expose valid pages and profiles at `GET /api/v1/facebook_pages` and `GET /api/v1/x_profiles`.
- `sentiment` and engagement-derived fields require checking provenance and methodology before publication.
- `linked_entry` may be absent; absence means no Morfeo news entry is currently linked, not that no external news exists.
- Timestamps should be interpreted in their explicit timezone and normalized to UTC for analytical storage.

## Security checklist

- Use environment-provided secrets only.
- Prefer HTTPS.
- Never log Authorization or X-API-Key headers.
- Never include tokens in analytics events or cache keys.
- Avoid returning raw `payload` to end users unless the downstream application is authorized.
- Apply output filtering in downstream agents when payloads contain provider-specific metadata.
- Cache public application responses only in accordance with access restrictions; social endpoints require authentication.

## OpenAPI reference

Machine-readable endpoint metadata is available at:

```text
/openapi.yaml
```

The OpenAPI document is useful for route discovery and parameter schemas. This guide remains the operational source for pagination semantics, payload interpretation, data provenance, and agent retry behavior.

## Related

- [API](api.md) - REST API endpoints and external provider integrations
- [FacebookEntry](models/facebook_entry.md) - Facebook persisted model
- [TwitterPost](models/twitter_post.md) - X/Twitter persisted model
- [Page](models/page.md) - Facebook page model
- [TwitterProfile](models/twitter_profile.md) - X/Twitter profile model
- [Development Guidelines](development_guidelines.md) - mandatory documentation workflow
