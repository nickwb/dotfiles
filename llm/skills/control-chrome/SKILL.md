---
name: control-chrome
description: Use when a task needs Chrome on the Windows host to be driven from WSL - for example when the user types /control-chrome, asks you to open, browse, click through, fill in, test, or screenshot a web page in their browser, or when the chrome-devtools MCP tools fail to connect.
---

# Control Chrome

## Overview

Claude in Chrome does not work from WSL. Instead, you drive Chrome with the `chrome-devtools` MCP
server (tools `mcp__chrome-devtools__*`). The server talks the Chrome DevTools Protocol (CDP) to a
separate Chrome instance on Windows that listens on port 9222.

Three parts must be in place:

| Part | Where | Who sets it up |
|---|---|---|
| A Chrome instance with `--remote-debugging-port=9222` and its own profile | Windows | You, from WSL |
| A `netsh portproxy` forward from the WSL adapter address to `127.0.0.1:9222`, and a firewall rule | Windows, needs admin | The user |
| The `chrome-devtools` MCP server, user scope | `~/.claude.json` | Done once. It finds the WSL gateway address each time it starts |

The Windows address of the WSL network changes when Windows restarts. After a restart, the forward is
stale and the debug Chrome is not running.

## Process

1. **Load the tools in one ToolSearch call.** For example:
   `select:mcp__chrome-devtools__list_pages,mcp__chrome-devtools__new_page,mcp__chrome-devtools__navigate_page,mcp__chrome-devtools__take_snapshot,mcp__chrome-devtools__click,mcp__chrome-devtools__fill,mcp__chrome-devtools__close_page`.
   Add other tools when the task needs them, such as `list_console_messages`,
   `list_network_requests`, or `take_screenshot`.

   If no `mcp__chrome-devtools__*` tools exist, run `claude mcp get chrome-devtools`. When the server
   is missing, add it again:

   ```
   claude mcp add -s user chrome-devtools -- fish -c 'nvm use lts >/dev/null; npx -y chrome-devtools-mcp@latest --browser-url=http://(ip route show default | string split " ")[3]:9222'
   ```

   A new server is not loaded into a running session. Tell the user to type `/exit`, then
   `claude --continue`.

2. **Check that WSL can reach Chrome:**

   ```bash
   curl -s -m 3 "http://$(ip route show default | cut -d' ' -f3):9222/json/version"
   ```

   JSON with a `webSocketDebuggerUrl` means the connection works. Go to step 5.

3. **If WSL cannot reach Chrome, check Chrome on Windows:**

   ```bash
   cd /mnt/c && powershell.exe -NoProfile -Command "try { (Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 http://127.0.0.1:9222/json/version).StatusCode } catch { 'down' }"
   ```

   If the result is `down`, start the debug Chrome yourself. Always open it on `about:blank`:

   ```bash
   cd /mnt/c && powershell.exe -NoProfile -Command 'Start-Process -FilePath "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe" -ArgumentList "--remote-debugging-port=9222","--user-data-dir=$env:LOCALAPPDATA\ChromeDebugProfile","about:blank"'
   ```

   Then do step 2 again.

4. **If Chrome is up on Windows but WSL still cannot reach it**, the port forward is missing or
   stale. You cannot get admin rights. Ask the user to open `%USERPROFILE%\tools\chrome-debug` in
   Explorer, right-click `chrome-debug-wsl.cmd`, and select "Run as administrator". Wait for the user
   to confirm, then do step 2 again.

5. **Do the task.** Call `list_pages` first. Open a new page with `new_page` for your work. Use an
   existing page only when the user asks you to. Use `take_snapshot` to read a page, and use a
   screenshot only when the layout matters. Close the pages you opened when you finish, unless the
   user wants to keep them.

## Rules

- **Follow the organisation's data handling rules.** Do not read production or customer data through
  the browser. Development, SIT, and UAT environments are permitted. If a page shows production
  customer data, stop and tell the user.
- **Do not type credentials, and do not complete a sign-in for the user.** The debug Chrome has its
  own profile. It does not have the user's usual sign-ins. Ask the user to sign in, then continue.
- **When you finish, tell the user that they can close the debug Chrome.** While it runs, any process
  on the machine can control it.

## Common mistakes

| Mistake | Result | Do this instead |
|---|---|---|
| Start Chrome with `cmd.exe /c start` | The Bash call does not return until it times out | Use `powershell.exe Start-Process` |
| Run `powershell.exe` from a Linux directory | Warnings about a UNC path | `cd /mnt/c` first |
| Put a PowerShell command that contains `$env:` in bash double quotes | Bash removes `$env`, and the path is wrong | Put the PowerShell command in bash single quotes |
| Hard-code `172.x.x.1` | Breaks after Windows restarts | Find the address with `ip route show default` |
| Start Chrome without `--user-data-dir` | Chrome ignores the debug port for the default profile | Use the `ChromeDebugProfile` directory |
| Add `--silent` to `nvm use` | fish `nvm` rejects it, and the MCP server does not start | Send the output to `/dev/null` |
| Retry a failed connection many times | Wasted time | Do steps 2 to 4 in order, and ask the user after step 4 |
