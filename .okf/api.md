---
type: concept
title: API
description: REST API v1 endpoints for entries, sites, tags, and topics with authentication and response formats
tags:
  - api
  - rest
  - endpoints
  - authentication
timestamp: 2026-12-02T00:00:00Z
---

# API

Morfeo exposes a REST API at `/api/v1/` for programmatic access to entries, sites, tags, and topics.

## Endpoints

The API is route-oriented and does not expose generic CRUD resources for topics, sites, or tags.

### Entries

- `GET /api/v1/entries/show?id=:id` - Find one entry by Morfeo ID
- `GET /api/v1/entries/popular` - Popular entries from the last day
- `GET /api/v1/entries/latest` - Latest entries
- `GET /api/v1/entries/search?query=:tag` - Entries associated with a tag name
- `GET /api/v1/entries/similar?url=:url` - Entries similar by tags to the entry matching the URL

### Topics

- `GET /api/v1/topics/popular` - Most popular topics
- `GET /api/v1/topics/latest` - Latest topics
- `GET /api/v1/topics/search?query=:term` - Topic name search

### Sites

- `GET /api/v1/sites/popular` - Most popular monitored news sites
- `GET /api/v1/sites/latest` - Latest monitored news sites
- `GET /api/v1/sites/search?query=:term` - News-site search

### Tags

- `GET /api/v1/tags/popular` - Most popular tags
- `GET /api/v1/tags/latest` - Latest tags
- `GET /api/v1/tags/search?query=:term` - Tag name search

### Facebook entries

- `GET /api/v1/facebook_entries` - List Facebook posts
- `GET /api/v1/facebook_entries/:id` - Show a Facebook post

Supported query parameters: `page_uid`, `tag`, `from`, `to`, `page`, and `per_page`.
Collection responses are compact: they include stable post identifiers, text, dates, normalized attachment metadata, metrics, sentiment, tags, a compact page `{id, uid, name, username, followers}`, and the complete linked news entry. Collection responses omit `payload`, persisted `attributes`, `page.site`, and `attachment.raw`. Show responses include `payload`, persisted `attributes`, attachment `raw`, and the complete page/site mirror.

### X/Twitter entries

- `GET /api/v1/x_entries` - List X posts
- `GET /api/v1/x_entries/:id` - Show an X post
- `GET /api/v1/twitter_posts` - Canonical Twitter posts route
- `GET /api/v1/twitter_entries` - Compatible Twitter alias

Supported query parameters: `profile_uid`, `tag`, `from`, `to`, `page`, and `per_page`.
Collection responses are compact: they include stable post identifiers, text, dates, normalized provider metrics, tags, a compact profile `{id, uid, name, username, followers, verified}`, and the complete linked news entry. Collection responses omit `payload`, persisted `attributes`, and `profile.site`. Show responses include `payload`, persisted `attributes`, and the complete profile/site mirror. X/Twitter `stats` is normalized from provider payload or persisted counters: provider omissions are `null`, while an explicitly reported `0` remains `0`.

### Catalog endpoints

- `GET /api/v1/facebook_pages` - Facebook page UID, name, username, follower count, and latest stored post time
- `GET /api/v1/x_profiles` - X/Twitter profile UID, name, username, follower count, and latest stored post time
- `GET /api/v1/tags` - Valid crawler tag codes, paginated with `page`, `per_page`, `count`, and `total`

Catalog endpoints require `MOOPIO_EDITORIAL_API_TOKEN` and support the same Bearer and `X-API-Key` authentication modes.

The Facebook and X catalogs are complete dumps: FB returns 80 rows and X 65 rows, `page` and `per_page` are ignored, and `meta.count` equals the full row count. Rows include `last_post_at`, which is the latest stored post time and can identify inactive catalog members. The tag catalog alone is paginated and exposes `total`. `/api/v1/tags?q=<term>` searches canonical `name` and comma-separated `variations` with a case-insensitive substring match.

Deploy verification: catalog routes first appeared at 17:30 -03:00 on 2026-12-02 and were followed by a latency incident; the verified redeploy baseline started at 18:30 -03:00. Agents should date cached assumptions from 18:30 -03:00 and re-run bounded smoke requests after future deploys.

Post collection `tag` filters match canonical `Tag.name` exactly and case-insensitively. They do not resolve aliases or variations; use `/api/v1/tags` as the source of canonical names. Post collection `meta` does not currently include `total`.

## Authentication

Social entry endpoints require `MOOPIO_EDITORIAL_API_TOKEN` to be configured in the environment.
Send it as `Authorization: Bearer <token>` or `X-API-Key: <token>`.
Missing or invalid credentials return `401` with `error: unauthorized`.

## Response Format

All endpoints return JSON responses with consistent structure:

```json
{
  "data": { ... },
  "meta": {
    "page": 1,
    "per_page": 25,
    "total": 100
  }
}
```

## Error Handling

Errors return appropriate HTTP status codes with JSON error objects:

```json
{
  "error": "not_found",
  "message": "Resource not found"
}
```

## Rate Limiting

Morfeo does not currently implement application-level rate limiting for `/api/v1` routes. Hosting infrastructure or a reverse proxy may enforce limits independently. Clients should therefore implement bounded retries for `429` and `5xx` responses and honor `Retry-After` when it is present.

## Route and date behavior

Unknown routes below `/api/v1` return `404` with `{"error":"not_found","message":"unknown route"}` and `application/json`. Bare date values are supported: `from` starts at 00:00:00 and `to` ends at 23:59:59.999 of the requested day.

## OpenAPI Specification

The API specification is available at `/openapi.yaml`. Agents should also read [API Consumption Guide for Agents](api_consumption_guide.md) for operational pagination, payload interpretation, identifier, retry, and security rules.

# External APIs Used

Morfeo integrates with several external APIs for data collection and processing.

## Facebook Graph API

**Base URL**: `https://graph.facebook.com`
**Version**: `v22.0`
**Authentication**: `FACEBOOK_API_TOKEN` environment variable

### Endpoints Used

- `GET /{version}/{page_id}/posts` - Fetch posts from a Facebook page
- `GET /{version}/{post_id}/comments` - Fetch comments for a post
- `GET /{version}/{page_id}` - Fetch page information
- `GET /{version}/{post_id}` - Fetch post statistics

### Services Using This API

- `FacebookServices::FanpageCrawler` - Crawls Facebook pages for posts
- `FacebookServices::CommentCrawler` - Crawls comments on posts
- `FacebookServices::UpdatePage` - Updates page information
- `FacebookServices::UpdateStats` - Updates post statistics

### Rate Limiting

- Default wait time: 60 seconds when rate limited
- Error codes handled: 4, 17, 32, 613
- Max retries: 3 with exponential backoff

## Twitter/X API

**Base URL**: `https://api.x.com`
**Authentication**: Bearer token + Guest token

### Endpoints Used

- `POST /1.1/guest/activate.json` - Activate guest session
- `GET /graphql/E8Wq-_jFSaU7hxVcuOPR9g/UserTweets` - Fetch user tweets via GraphQL

### Services Using This API

- `TwitterServices::GetPostsData` - Fetches tweets for a user
- `TwitterServices::GetProfileData` - Fetches user profile information
- `TwitterServices::GetPostsDataAuth` - Authenticated tweet fetching via proxy

### Authentication Flow

1. Obtain guest token via `/1.1/guest/activate.json`
2. Use guest token with Bearer token for API requests
3. Guest tokens expire and must be refreshed periodically

## Influencers API (Instagram)

**Base URL**: `https://www.influencers.com.py/api/v1`
**Authentication**: `INFLUENCERS_TOKEN` environment variable

### Endpoints Used

- `GET /profiles/{username}?token={token}` - Fetch Instagram profile data
- `GET /posts/{username}?token={token}` - Fetch Instagram posts data

### Services Using This API

- `InstagramServices::GetProfileData` - Fetches Instagram profile information
- `InstagramServices::GetPostsData` - Fetches Instagram posts
- `InstagramServices::UpdateProfile` - Updates profile information
- `InstagramServices::ProcessPosts` - Processes fetched posts

## Scrape.do API

**Base URL**: `https://api.scrape.do`
**Authentication**: `SCRAPE_DO_API_TOKEN` environment variable

### Endpoints Used

- `GET /?token={token}&url={url}&...` - Fetch URL through proxy with options

### Services Using This API

- `ProxyCrawlerServices::ProxyClient` - Primary proxy client for all proxy crawling
- `HeadlessCrawlerServices::BrowserManager` - Fallback for Cloudflare-protected sites
- `TwitterServices::GetPostsDataAuth` - Twitter API access through proxy

### Features Used

- JavaScript rendering
- Cloudflare bypass
- Custom headers
- Wait for selectors
- Timeout configuration (90 seconds)

### Retry Logic

- Max retries: 3
- Exponential backoff (2s, 4s, 8s)
- Request timeout: 90 seconds

## HTTP Client Libraries

Morfeo uses the following HTTP client libraries:

- **HTTParty** - Primary HTTP client for all API requests
- **Open-uri** - Used for simple URL fetching (Facebook)
- **Selenium WebDriver** - For headless browser automation
