# Optional rating import format

The app includes a small JSON importer for a user-provided, authorized rating snapshot.

```json
{
  "source": "Your authorized data source",
  "season": "Arena pool identifier",
  "updatedAt": "2026-12-01T12:00:00Z",
  "ratings": [
    { "cardID": "EXAMPLE_001", "name": "Example Card", "score": 72.5 }
  ]
}
```

The importer also accepts an authorized card-pick response with a `data` object keyed by card ID. It prefers `arenasmith_dyn.score` and falls back to `arenasmith.score`, including numeric strings. Missing scores are omitted. Imported response freshness and draft context cannot be verified.

The live selector fetches HearthArena's public tier list independently and makes no HSReplay API requests.
