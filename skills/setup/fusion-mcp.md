# Connecting Fusion

Dvalin's plugin brings an MCP server entry called `fusion` (shown in `/mcp` as `plugin:dvalin:fusion`). It points at Fusion's built-in MCP server on this computer: `http://127.0.0.1:27182/mcp`. Claude Code connects to it when a session starts; if Fusion isn't running then, the entry shows as failed. That is normal and harmless.

## Enable it

1. Start Fusion and sign in.
2. In Fusion: **Preferences → General → API**, turn on **Fusion MCP Server**, and apply. Fusion must keep running while you model.
3. Connect Claude Code to it:
   - first run, right after installing Dvalin in this session: type `/reload-plugins`;
   - otherwise: type `/mcp`, pick `plugin:dvalin:fusion`, choose **Reconnect**;
   - or restart Claude Code and type `/dvalin:setup` again: once the archive exists, its health check shows whether Fusion answers.
4. Check: one harmless read call, `fusion_mcp_read` with `{"queryType":"document","operation":"open"}`. A reply that lists the open documents (zero is fine) means it works. The tool roles are in the `dvalin:fusion-modeling` skill.

## Troubleshooting

Work down the list; stop at the first fix that works. None of this blocks setup: Dvalin works without Fusion, and `/dvalin:setup` checks it again later (the `fusion-mcp` line of its health check).

1. **Is Fusion's server answering?** Ask before running this probe (it needs a JSON body; a bare POST hangs):

   ```
   curl -s -m 2 -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' -d '{}' http://127.0.0.1:27182/mcp
   ```

   - `200` (or any other number): the server is up, so the problem is on Claude Code's side: go to step 2.
   - `000`: nothing answers. Fusion isn't running, the **Fusion MCP Server** setting is off, or it uses another port (step 4).
2. **The server failed at session start.** A `fusion` entry that failed because Fusion wasn't running yet stays failed until you reconnect: `/mcp` → `plugin:dvalin:fusion` → **Reconnect**.
3. **`127.0.0.1`, never `localhost`.** Fusion refuses `http://localhost:27182/mcp` with HTTP 403. Dvalin's entry already uses `127.0.0.1`. If the user added their own entry with `localhost`, it won't work.
4. **Port 27182 busy, or Fusion on another port.** Find what holds the port:
   - macOS: `lsof -i :27182`
   - Windows: `netstat -ano | findstr 27182`

   If another program holds it, the user closes that program and restarts Fusion (the main fix). If Fusion really uses another port, point Dvalin at it with the environment variable `DVALIN_FUSION_URL`, e.g. `http://127.0.0.1:27183/mcp`. It can't change from inside a running session, so the user sets it and then restarts Claude Code:
   - in the shell before starting Claude Code: `export DVALIN_FUSION_URL=http://127.0.0.1:27183/mcp` (macOS: add that line to `~/.zprofile` to keep it); on Windows `setx DVALIN_FUSION_URL http://127.0.0.1:27183/mcp`, then open a new window;
   - or in Claude Code's user settings, under `env`: `"DVALIN_FUSION_URL": "http://127.0.0.1:27183/mcp"`.
5. **Two Fusion servers.** The health check's `duplicate-fusion` line warns when the archive's own `.mcp.json` also defines a `fusion` server, next to the plugin's. Two entries confuse which tools are used. Offer to remove the `fusion` entry from `<archive>/.mcp.json`, and edit it only after the user agrees (keep any other servers in that file).
6. **Firewall, VPN or security software.** Some block local connections, even to `127.0.0.1`. Ask the user to allow Fusion and Claude Code to talk locally, or to pause the VPN, then reconnect via `/mcp`.

If nothing works, say so plainly, finish setup without Fusion, and tell the user that `/dvalin:setup` (re-run) checks the connection again.
