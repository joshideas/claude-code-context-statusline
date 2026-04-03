# Claude Code Context Statusline

A two-line status bar for Claude Code that displays real-time session metrics: token usage, context window, cost, duration, and rate limits.

```
Opus 4.6 (1M context) ████░░░░░░ 42%  3m5s
in:9404 out:29110 cr:74448 cw:564 $3.39 | 5h:22% 7d:5%
```

## What it shows

**Line 1:**
- **Model name** (cyan) — current model and context size
- **Context window progress bar** — color-coded: green < 50%, yellow 50-79%, red >= 80%
- **Session duration** — wall-clock time since session started

**Line 2:**
- **Input/Output tokens** — cumulative non-cached input and output tokens across the session
- **Cache read/write** (purple) — tokens read from and written to Anthropic's prompt cache (current turn)
- **Session cost** (yellow) — total USD cost, calculated by Claude Code
- **Rate limits** — 5-hour and 7-day usage percentages (Claude Pro/Max only), color-coded same as context bar

## How it works

Claude Code pipes a JSON object to the statusline script via stdin on every update (after each assistant message, permission change, or vim mode toggle). The script parses the JSON with `jq` and prints formatted output. Claude Code displays whatever the script prints at the bottom of the terminal.

No external database, no pricing configuration, no API keys needed. All data comes from Claude Code's built-in session JSON.

### Data source details

| Field | Source | Scope |
|---|---|---|
| `context_window.total_input_tokens` | Statusline JSON | Cumulative, session lifetime (non-cached input only) |
| `context_window.total_output_tokens` | Statusline JSON | Cumulative, session lifetime |
| `current_usage.cache_read_input_tokens` | Statusline JSON | Current turn only |
| `current_usage.cache_creation_input_tokens` | Statusline JSON | Current turn only |
| `cost.total_cost_usd` | Statusline JSON | Cumulative, session lifetime (calculated by Claude Code) |
| `cost.total_duration_ms` | Statusline JSON | Wall-clock time since session started |
| `rate_limits.five_hour.used_percentage` | Statusline JSON | Rolling 5-hour window (Pro/Max only) |
| `rate_limits.seven_day.used_percentage` | Statusline JSON | Rolling 7-day window (Pro/Max only) |

> **Note on token counts:** `total_input_tokens` only counts tokens that were *not* served from cache. The bulk of input is typically served via cache reads (`cr`), which are billed at a much lower rate. The `in` + `cr` + `cw` together represent the full input context.

## Prerequisites

- [Claude Code](https://docs.anthropic.com/en/docs/claude-code) installed
- [`jq`](https://jqlang.github.io/jq/) — command-line JSON processor

Install `jq` if you don't have it:

```bash
# Debian/Ubuntu
sudo apt install jq

# macOS
brew install jq

# Arch
sudo pacman -S jq
```

## Installation

### 1. Create the script

Save the following to `~/.claude/statusline-command.sh`:

```bash
#!/usr/bin/env bash
# Claude Code statusLine — session token usage & cost
# Resets when session_id changes (new session, resumed session, or context clear)

input=$(cat)

model=$(echo "$input" | jq -r '.model.display_name // ""')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
session_id=$(echo "$input" | jq -r '.session_id // empty')
total_cost=$(echo "$input" | jq -r '.cost.total_cost_usd // empty')
total_input=$(echo "$input" | jq -r '.context_window.total_input_tokens // empty')
total_output=$(echo "$input" | jq -r '.context_window.total_output_tokens // empty')
cache_write=$(echo "$input" | jq -r '.context_window.current_usage.cache_creation_input_tokens // 0')
cache_read=$(echo "$input" | jq -r '.context_window.current_usage.cache_read_input_tokens // 0')
duration_ms=$(echo "$input" | jq -r '.cost.total_duration_ms // 0')
rate_5h=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
rate_7d=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

# --- Line 1: Model + Context bar ---
line1=""
if [ -n "$model" ]; then
    line1+="\033[1;36m${model}\033[0m"
fi

if [ -n "$used_pct" ]; then
    pct_int=$(printf '%.0f' "$used_pct")
    # Color: green <50%, yellow 50-79%, red >=80%
    if [ "$pct_int" -ge 80 ]; then
        bar_color="\033[1;31m"
    elif [ "$pct_int" -ge 50 ]; then
        bar_color="\033[1;33m"
    else
        bar_color="\033[1;32m"
    fi
    # Progress bar (10 chars)
    filled=$((pct_int / 10))
    empty=$((10 - filled))
    bar=""
    [ "$filled" -gt 0 ] && printf -v fill_str "%${filled}s" && bar="${fill_str// /█}"
    [ "$empty" -gt 0 ] && printf -v empty_str "%${empty}s" && bar="${bar}${empty_str// /░}"
    line1+=" ${bar_color}${bar} ${pct_int}%%\033[0m"
fi

# Duration
if [ "$duration_ms" -gt 0 ]; then
    mins=$((duration_ms / 60000))
    secs=$(((duration_ms % 60000) / 1000))
    line1+=" \033[0;37m${mins}m${secs}s\033[0m"
fi

# --- Line 2: Tokens + Cost ---
line2=""
if [ -n "$total_input" ] && [ -n "$total_output" ]; then
    line2+="\033[0;37min:\033[1;37m${total_input}\033[0;37m out:\033[1;37m${total_output}\033[0m"

    # Cache stats
    if [ "$cache_read" -gt 0 ] || [ "$cache_write" -gt 0 ]; then
        line2+=" \033[0;35mcr:${cache_read} cw:${cache_write}\033[0m"
    fi
fi

if [ -n "$total_cost" ]; then
    line2+=" \033[1;33m\$$(printf '%.2f' "$total_cost")\033[0m"
fi

# Rate limits (Pro/Max subscribers only)
if [ -n "$rate_5h" ] || [ -n "$rate_7d" ]; then
    line2+=" \033[0;37m|"
    if [ -n "$rate_5h" ]; then
        r5=$(printf '%.0f' "$rate_5h")
        if [ "$r5" -ge 80 ]; then r5_color="1;31"
        elif [ "$r5" -ge 50 ]; then r5_color="1;33"
        else r5_color="1;32"; fi
        line2+=" \033[${r5_color}m5h:${r5}%%\033[0;37m"
    fi
    if [ -n "$rate_7d" ]; then
        r7=$(printf '%.0f' "$rate_7d")
        if [ "$r7" -ge 80 ]; then r7_color="1;31"
        elif [ "$r7" -ge 50 ]; then r7_color="1;33"
        else r7_color="1;32"; fi
        line2+=" \033[${r7_color}m7d:${r7}%%\033[0;37m"
    fi
    line2+="\033[0m"
fi

printf "${line1}\n${line2}"
```

### 2. Make it executable

```bash
chmod +x ~/.claude/statusline-command.sh
```

### 3. Add to settings

Add the `statusLine` block to your `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash ~/.claude/statusline-command.sh"
  }
}
```

If you already have a `settings.json`, just merge the `statusLine` key into your existing config.

### 4. Restart Claude Code

The statusline appears after your next interaction with Claude Code. Fields like `current_usage` and `rate_limits` populate after the first API call.

## Testing

Verify the script works with mock data:

```bash
echo '{"model":{"display_name":"Claude Opus 4.6"},"context_window":{"used_percentage":42.5,"total_input_tokens":9404,"total_output_tokens":29110,"context_window_size":1000000,"current_usage":{"input_tokens":1,"output_tokens":63,"cache_creation_input_tokens":564,"cache_read_input_tokens":74448},"remaining_percentage":58},"cost":{"total_cost_usd":3.39,"total_duration_ms":185000},"session_id":"test","rate_limits":{"five_hour":{"used_percentage":22},"seven_day":{"used_percentage":5}}}' | bash ~/.claude/statusline-command.sh
```

## Color coding

All percentage-based indicators use consistent color thresholds:

| Usage | Color |
|---|---|
| < 50% | Green |
| 50% - 79% | Yellow |
| >= 80% | Red |

This applies to the context window bar and both rate limit indicators.

## FAQ

**Where does the cost come from?**
Claude Code calculates `cost.total_cost_usd` internally based on the model and token usage. It's piped to the script via stdin — there's no pricing table to configure.

**Does it include subagent/tool usage?**
Yes. The cumulative fields (`total_input_tokens`, `total_output_tokens`, `total_cost_usd`) include all API calls in the session, including subagents.

**What happens when I resume an old session?**
Claude Code restores session state, so the statusline shows the historical totals from that session and continues accumulating.

**Why are `in` tokens so low?**
`total_input_tokens` only counts non-cached input. Most of the input (system prompt, tool definitions, conversation history) is served from Anthropic's prompt cache and shows up in `cr` (cache read) instead. This is normal and means caching is working efficiently.

**Why don't I see rate limits?**
Rate limits only appear for Claude Pro/Max subscribers, and only after the first API response in the session.
