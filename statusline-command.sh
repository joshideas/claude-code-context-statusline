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

# Rate limits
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
