# D365 F&O MCP proxy

A small local HTTP proxy that lets **Claude Code** use the **Dynamics 365 ERP MCP server** of a cloud environment with an app-only Entra app.

## Do you need it?

The ERP MCP server (`https://<env>.operations.dynamics.com/mcp`) wants an Entra ID token. Which way you can get one depends on what your project gives you:

| You have | Use |
|---|---|
| **No Entra app** (most projects) | The stdio proxy [claude-code-d365fo-mcp](https://github.com/axpolik/claude-code-d365fo-mcp), which takes the token from your Azure CLI sign-in. On a development VM, the browser route in [d365mcp-local-vhd](../d365mcp-local-vhd/README.md). |
| An Entra app for interactive sign-in (public client) | No proxy: [connect directly](#connect-directly-with-an-entra-app). |
| An Entra app with a client secret (client credentials), mapped to a D365 user | This proxy. Claude Code signs in interactively only, so it can't use such an app itself. |

On a cloud environment, the client ID must be on the form **System administration > Setup > Allowed MCP clients** (`?mi=McpAllowedClient`) with *Allowed* = Yes: your app's, or `04b07795-8ddb-461a-bbee-02f9e1bf7b46` for the Azure CLI. A database refresh overwrites that form.

## Connect directly with an Entra app

1. **The app,** created by whoever manages Entra ID: a public client with the redirect URI `http://localhost:8765/callback` under *Mobile and desktop applications*, and *Allow public client flows* = Yes.
2. **D365:** add its client ID to *Allowed MCP clients*.
3. **Claude Code:** register the server without a client secret, then sign in with `/mcp`:

   ```
   claude mcp add --transport http --client-id <app-client-id> --callback-port 8765 d365fo https://<env>.operations.dynamics.com/mcp
   ```

The tools run as the signed-in user, with that user's D365 security.

| Problem | Cause |
|---|---|
| `AADSTS50011` | The redirect URI isn't registered on the app. The client ID of a Microsoft app, such as VS Code, fails this way too. |
| `AADSTS7000218` (client secret required) | The redirect URI is under *Web*. Move it to *Mobile and desktop applications* and allow public client flows. |
| `AADSTS900971` | The app has no redirect URI: it's made for client credentials. Use the proxy. |
| Connection times out at the start | A sandbox can need 20 s or more. Set `MCP_TIMEOUT` to `120000` in the `env` block of `~/.claude/settings.json`. |

## How it works

```
Claude Code  ──►  http://127.0.0.1:8899/mcp   (no auth)
                        │  proxy.py
                        │  • mints an app-only token (client_credentials)
                        │  • caches + refreshes it (~1h lifetime)
                        │  • injects "Authorization: Bearer <token>"
                        ▼
                  https://<env>.operations.dynamics.com/mcp
```

The proxy is a transparent pass-through: it forwards every MCP request/response (including
streamed Server-Sent Events) unchanged, only adding the bearer token. Claude Code sees a plain,
unauthenticated local MCP endpoint and never deals with tokens or expiry.

## Files

| File | Purpose |
|------|---------|
| `proxy.py` | The proxy. Stdlib only (Python 3). Binds `127.0.0.1` only. |
| `config.json` | Non-secret config: tenant, client ID, resource, upstream URL, port. |
| `MCP-REFERENCE.md` | Full reference for the D365 ERP MCP server and its 22 tools. |

## Running it

The **client secret is never stored on disk** — it is passed via an environment variable:

```powershell
$env:D365MCP_CLIENT_SECRET = "<secret>"
py C:\Tools\d365mcp-proxy\proxy.py
```

Registered in Claude Code with:

```
claude mcp add --transport http d365fo http://127.0.0.1:8899/mcp
```

## Things to remember

- **The proxy must stay running** for the connection to work (like keeping VS Code open).
- Every action runs as the **mapped D365 user**, not as you. If that user is a system administrator, so is the
  agent: treat all writes and deletes as high-impact, or map the app to a user with fewer rights.
- **Rotate the client secret** periodically; relaunch with the new value in `D365MCP_CLIENT_SECRET`.
- Not yet a background service — closing the terminal stops it.
