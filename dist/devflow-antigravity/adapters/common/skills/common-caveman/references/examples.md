# Caveman Compression Examples (`common-caveman`)

Before/after transformation examples illustrating terse compression with full technical accuracy.

| Before | After |
| --- | --- |
| "The issue is that your component creates a new object reference on each render cycle." | "New object ref each render." |
| "I'd recommend wrapping it in `useMemo` to prevent unnecessary re-renders." | "Wrap in `useMemo`." |
| "You should consider adding a null check before accessing that property." | "Add null check before property access." |
| "The auth middleware fails because the token expiry check uses `<` instead of `<=`." | "Auth middleware: expiry check use `<` not `<=`." |
| "Connection pooling reuses open connections instead of creating new ones per request." | "Pool reuse open DB connections. No new connection per request. Skip handshake overhead." |
