# Lines configured by zsh-newuser-install
HISTFILE=~/.histfile
HISTSIZE=1000
SAVEHIST=1000
setopt nomatch
unsetopt autocd beep extendedglob notify
unsetopt PROMPT_SP
bindkey -e
bindkey "^[[1;5D" backward-word   # Ctrl+Left:  back a word
bindkey "^[[1;5D" backward-word   # Ctrl+Left:  back a word
# End of lines configured by zsh-newuser-install
# The following lines were added by compinstall
zstyle :compinstall filename '/home/robbie/.zshrc'

autoload -Uz compinit
compinit
# End of lines added by compinstall

# dedups PATH
typeset -U path PATH

alias ls='ls -aF'
# clear also resets the first-prompt flag so a cleared screen has no top gap
alias clear='command clear; unset _PROMPT_NEWLINE_READY'
alias zload='source ~/.zshrc'
alias bwsesh='export BW_SESSION=$(bw unlock --raw)'
alias vlt='cd ~/.vlt-mnt && ls'
alias vltopen='gocryptfs ~/.vlt ~/.vlt-mnt'
alias vltclose='fusermount3 -u ~/.vlt-mnt'
alias vltkeys='source ~/.vlt-mnt/keys.sh && echo "keys loaded"'
alias vltget='vltopen && vltkeys && vltclose'
alias tor='torbrowser-launcher'
alias pwroff='shutdown now'

# Work AWS is opt-in: the default profile is the personal account, and work
# credentials only exist between `work` (signs in if needed) and `workdone`.
function work() {
    aws sts get-caller-identity --profile work &>/dev/null \
        || aws sso login --profile work || return
    aws ec2 start-instances --region us-east-1 --instance-ids i-0eb6a4da2cf5ec290 --profile work
    aws ssm start-session --region us-east-1 --target i-0eb6a4da2cf5ec290 --profile work
}

function workdone() {
    aws sso logout --profile work && echo "work AWS credentials cleared"
}

# Yazi shell wrapper (cd on quit)
function y() {
	local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
	yazi "$@" --cwd-file="$tmp"
	if cwd="$(command cat -- "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
		builtin cd -- "$cwd"
	fi
	rm -f -- "$tmp"
}

eval "$(starship init zsh)"

autoload -Uz add-zsh-hook
# Blank line between prompts for breathing room, but not before the
# first prompt of the session (avoids a gap at the top of a fresh terminal).
_prompt_newline() {
	if [[ -n $_PROMPT_NEWLINE_READY ]]; then
		print
	fi
	_PROMPT_NEWLINE_READY=1
}
#add-zsh-hook precmd _prompt_newline

eval "$(zoxide init zsh)"
eval "$(direnv hook zsh)"

# fzf — Ctrl+R history, Ctrl+T file, Alt+C cd, ** completion
source /usr/share/fzf/key-bindings.zsh
source /usr/share/fzf/completion.zsh

# zsh-syntax-highlighting must be sourced last
source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

export EDITOR=nvim
export PATH="$HOME/.local/bin:$HOME/go/bin:$PATH"
export PATH=~/.npm-global/bin:$PATH
export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/ssh-agent.socket"
export GPG_TTY=$(tty)
# LS_COLORS and fzf's colors, from this machine's theme (theme/retheme writes shell.zsh). Each
# prompt re-reads it once a retheme has rewritten it, so open shells follow a palette switch too.
zmodload -F zsh/stat b:zstat
typeset -g _theme_mtime=0
_theme_load() {
  local f=$HOME/.config/theme/shell.zsh
  local -a st
  zstat -A st +mtime -- $f 2>/dev/null || return
  (( st[1] == _theme_mtime )) && return
  _theme_mtime=$st[1]
  source $f
}
_theme_load
autoload -Uz add-zsh-hook
add-zsh-hook precmd _theme_load

export NEWT_COLORS='
root=white,black
window=white,black
border=blue,black
title=yellow,black
label=white,black
button=black,white
actbutton=white,blue
listbox=white,black
actlistbox=black,white
textbox=white,black
acttextbox=black,white
entry=white,black
disentry=gray,black
checkbox=white,black
actcheckbox=black,blue
helpline=gray,black
'

# java
export JAVA_HOME=/usr/lib/jvm/default
export PATH="$JAVA_HOME/bin:$PATH"

# Workload tag for cpu-templog / gpu-templog CSVs.
#   tag <name>   set the current tag (written to each sample row)
#   tag          print the current tag
#   tag clear    clear the tag
tag() {
    local f="${XDG_STATE_HOME:-$HOME/.local/state}/templog/tag"
    mkdir -p "${f:h}"
    case "$1" in
        "")        [[ -s $f ]] && cat "$f" && echo || echo "(no tag)" ;;
        clear|off) : > "$f"; echo "tag cleared" ;;
        *)         printf '%s' "$1" > "$f"; echo "tag set: $1" ;;
    esac
}

# --worktree refuses to run until the folder's trust dialog has been accepted, so a
# repo that isn't trusted yet (no hasTrustDialogAccepted in ~/.claude.json for $PWD
# or the repo root) gets a plain session first, which shows the dialog.
_claude_trusted() {
  local top=$(git rev-parse --show-toplevel 2>/dev/null)
  jq -e --arg a "$PWD" --arg b "$top" \
    '.projects // {} | (.[$a].hasTrustDialogAccepted // false) or (.[$b].hasTrustDialogAccepted // false)' \
    ~/.claude.json &>/dev/null
}

# Start interactive Claude Code sessions in their own git worktree (claude --worktree)
# when launched from a repo's main checkout. Passes straight through for resumes,
# -p/--print, --bg, explicit -w, subcommands, already-linked worktrees, and
# outside git. CLAUDE_NO_WT=1 claude  → plain session in the main checkout.
claude() {
  local a
  for a in "$@"; do
    case $a in -w|--worktree*|-c|--continue|-r|--resume*|-p|--print|--bg|--background)
      command claude "$@"; return ;;
    esac
  done
  case $1 in agents|attach|mcp|plugin|doctor|update|setup-token) command claude "$@"; return ;; esac
  if git rev-parse --is-inside-work-tree &>/dev/null \
     && [[ $(git rev-parse --path-format=absolute --git-dir) == $(git rev-parse --path-format=absolute --git-common-dir) ]] \
     && [[ -z $CLAUDE_NO_WT ]] \
     && _claude_trusted; then
    command claude --worktree "$@"
  else
    command claude "$@"
  fi
}

# Rust/cargo binaries (tree-sitter CLI, etc.) — needed by nvim-treesitter to build parsers
export PATH="$HOME/.cargo/bin:$PATH"

# Host-specific settings — keep last so they can override anything above.
# Provided by the zsh-xps / zsh-hotdog stow packages.
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
