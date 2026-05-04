# SearXNG-Crystal

A lightweight meta-search server written in Crystal. Queries multiple search engines in round-robin and returns a SearXNG-compatible JSON response. No JavaScript, no tracking, no API keys required.

## Engines

| Engine | Method | Status |
|---|---|---|
| DuckDuckGo | HTTP + lexbor | ✅ Default |
| Startpage | HTTP + lexbor | ✅ Default |
| Brave | HTTP + lexbor | ✅ Default |
| Mojeek | HTTP + lexbor | ✅ Default |
| Yahoo | HTTP + lexbor | ✅ Default |
| Bing | HTTP + lexbor | Available (off by default — result quality varies by IP) |

## Requirements

- Crystal >= 1.20.1
- `shards install`

## Running

```sh
shards build
./bin/searxng
```

Reads `config.toml` from the working directory.

## API

```
GET /search?q=<query>&count=<n>
```

| Param | Default | Notes |
|---|---|---|
| `q` | — | Required. Search query. |
| `count` | 5 | Number of results (1–10). |
| `format` | json | Only JSON is supported. |

**Response** (SearXNG-compatible):

```json
{
  "query": "crystal programming language",
  "number_of_results": 5,
  "results": [
    {
      "title": "The Crystal Programming Language",
      "url": "https://crystal-lang.org/",
      "content": "Crystal is a general-purpose...",
      "engine": "duckduckgo"
    }
  ]
}
```

## Configuration

```toml
[server]
host = "0.0.0.0"
port = 8080

[cache]
enabled = true
ttl_seconds = 300   # How long results are cached
max_entries = 500   # Max cached queries; oldest evicted when full

[engines]
enabled = ["duckduckgo", "startpage", "brave", "mojeek", "yahoo"]
```

## Logging

Set `LOG_LEVEL=DEBUG` to see cache hit/miss and per-engine activity.

```sh
LOG_LEVEL=DEBUG ./bin/searxng
```

## License

AGPL-3.0 — portions ported from [SearXNG](https://github.com/searxng/searxng).
