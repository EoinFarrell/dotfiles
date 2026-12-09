#!/usr/bin/env bash
# Claude hook wrapper around tmux-agent-indicator's agent-state.sh.
#
# Adds two things the plugin doesn't do:
#   1. Colours the tab and pane background of the *active* window/pane on
#      needs-input. The plugin skips
#      it (it assumes you're looking at the window), so a prompt sitting in the
#      window you're in never changes the tab.
#   2. A "post-tool" event: once a permission is answered and the tool runs, a
#      pane still marked needs-input goes back to running, clearing the colour.
#
#   3. A "clear-tab <pane_id>" event, run from a tmux pane-focus-in hook. Dismissing
#      a permission prompt fires no Claude hook, so without this the tab stays
#      coloured until the next prompt. The plugin already clears the pane
#      background on focus; this does the same for the tab.
#
# Usage: tmux-agent-indicator-wrapper.sh <off|running|needs-input|done|post-tool>
#        tmux-agent-indicator-wrapper.sh clear-tab <pane_id>
#
# Colours come from the plugin's own @agent-indicator-needs-input-window-title-*
# options, so there's one place to change them (tmux/.tmux.conf).
set -u

state="${1:-}"
dir="${TMUX_AGENT_INDICATOR_DIR:-$HOME/.tmux/plugins/tmux-agent-indicator}"
pane="${TMUX_PANE:-}"
marker='@agent-active-tab'
pane_marker='@agent-active-bg'

[ -n "$state" ] || exit 0
[ -n "${TMUX:-}" ] || exit 0

if [ "$state" = "clear-tab" ]; then
    pane="${2:-}"
elif [ "$state" = "post-tool" ]; then
    current=$(tmux show-environment -g "TMUX_AGENT_PANE_${pane}_STATE" 2>/dev/null | sed 's/^[^=]*=//')
    [ "$current" = "needs-input" ] || exit 0
    state="running"
fi

[ "$state" = "clear-tab" ] || "$dir/scripts/agent-state.sh" --agent claude --state "$state"

[ -n "$pane" ] || exit 0
window=$(tmux display-message -p -t "$pane" '#{window_id}') || exit 0
active=$(tmux display-message -p -t "$pane" '#{window_active}')
pane_active=$(tmux display-message -p -t "$pane" '#{pane_active}')

if [ "$state" = "needs-input" ]; then
    if [ "$active" = "1" ]; then
        bg=$(tmux show-option -gqv @agent-indicator-needs-input-window-title-bg)
        fg=$(tmux show-option -gqv @agent-indicator-needs-input-window-title-fg)
        if [ -n "$bg" ] && [ -n "$fg" ]; then
            tmux set-window-option -qt "$window" window-status-current-style "bg=$bg,fg=$fg"
            tmux set-window-option -qt "$window" "$marker" 1
        fi
    fi
    if [ "$active" = "1" ] && [ "$pane_active" = "1" ]; then
        panebg=$(tmux show-option -gqv @agent-indicator-needs-input-bg)
        if [ -n "$panebg" ] && [ "$panebg" != "default" ]; then
            tmux select-pane -t "$pane" -P "bg=$panebg"
            tmux set-option -pt "$pane" "$pane_marker" 1
        fi
    fi
elif [ -n "$(tmux show-options -wqvt "$window" "$marker")" ]; then
    tmux set-window-option -qt "$window" -u window-status-current-style
    tmux set-window-option -qt "$window" -u "$marker"
fi

if [ "$state" != "needs-input" ] && [ -n "$(tmux show-options -pqvt "$pane" "$pane_marker")" ]; then
    tmux select-pane -t "$pane" -P 'bg=default,fg=default'
    tmux set-option -pu -t "$pane" "$pane_marker"
fi

tmux refresh-client -S 2>/dev/null || true
exit 0
