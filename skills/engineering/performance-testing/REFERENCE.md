# Performance testing: tool reference

Command syntax and output parsing for each tool `performance-testing/SKILL.md` may select. Substitute the real target/headers/body gathered in the interview step - never hardcode an example value from here.

## Backend API tools

### ab (Apache Bench) - the fallback

```
ab -n <requests> -c <concurrency> -H "Authorization: Bearer <token>" <url>
```

- `-p <file>` + `-T <content-type>` for a POST body (ab needs the body in a file, not inline).
- `-n` should be comfortably larger than `-c` (e.g. 20-50x) so the run is long enough to be stable.
- Output gives requests/sec and a "Percentage of the requests served within a certain time" table - read p50/p95/p99 off that table (labelled 50%, 95%, 99%).
- "Failed requests" in the output is the error count; also check for non-2xx counts if the target returns them without ab flagging a failure.
- ab does not support custom HTTP methods other than GET/POST/PUT/HEAD without patches - if the target needs another verb, prefer a different tool.

### hey

```
hey -n <requests> -c <concurrency> -m <METHOD> -H "Header: value" -d '<body>' <url>
```

- Prints mean, and a percentile distribution (50%, 90%, 95%, 99%) directly - no manual table reading.
- `-z <duration>` runs for a fixed duration instead of a fixed request count; useful for longer soak-style baseline runs.

### wrk

```
wrk -t<threads> -c<connections> -d<duration> --latency -H "Header: value" <url>
```

- `-t` is OS threads (keep at or below core count), `-c` is concurrent connections - concurrency is `-c`, not `-t`.
- `--latency` is required to get the percentile breakdown; without it wrk only reports mean/stdev/max.
- POST body / custom methods need a small Lua script passed via `-s` (wrk has no body flag) - only reach for this if the simpler tools can't do the job.

### k6

```
k6 run script.js
```

- Needs a JS script, not flags; a minimal one sets `vus` and `duration` (or a `stages` array to encode the escalation directly in one script) and does `http.get`/`http.post` with headers/body from the interview.
- Built-in `http_req_duration` metric reports p50/p95/p99 automatically in the end-of-run summary; `http_req_failed` gives the error rate.
- Best fit when the "load" is a multi-step scenario (login then hit an endpoint) rather than one URL.

### siege

```
siege -c <concurrency> -r <repetitions> -H "Header: value" <url>
```

- Or `-t<duration>` for a time-boxed run instead of fixed repetitions.
- Summary reports availability (inverse of error rate), transaction rate, and response time, but no percentile breakdown - weaker fit if the user's SLO is percentile-based.

## Frontend tools

### Lighthouse / lighthouse-ci

```
lighthouse <url> --output json --output-path report.json --only-categories performance
```

- Single run gives one data point, not a load series - "escalation" for a frontend usually means repeating the run N times to check variance, or running it under increasing concurrent browser sessions if testing server capacity under real page-load traffic (combine with an API-style tool hitting the same origin to simulate background load).
- Key metrics in the JSON: `audits["first-contentful-paint"]`, `largest-contentful-paint`, `interactive` (Time to Interactive), `total-blocking-time`. The `performance` category score is a weighted composite - report the underlying metrics too, not just the score.
- `lighthouse-ci` (`lhci autorun`) wraps repeated runs with median-of-N and a config file (`lighthouserc.js`) if one already exists in the repo - prefer it over raw `lighthouse` when present, since it's already tuned for this repo's budget/assertions.

### Fallback when neither is available

```
curl -s -o /dev/null -w 'total:%{time_total} ttfb:%{time_starttransfer}\n' <url>
```

Run this in a loop for a rough timing signal. State clearly that this measures server response time only, not real browser rendering/paint metrics - it's a substitute, not equivalent to Lighthouse.
