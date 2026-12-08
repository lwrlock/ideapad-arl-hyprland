# Fast modern Zsh config
export PATH="$HOME/.local/bin:$PATH"
export EDITOR=code

HISTFILE="$HOME/.zsh_history"
HISTSIZE=20000
SAVEHIST=20000
setopt HIST_IGNORE_DUPS SHARE_HISTORY AUTO_CD

autoload -Uz compinit && compinit -C

alias fd='fdfind'
alias bat='batcat'
alias ll='ls -lah --color=auto'
alias gs='git status -sb'
alias doctor='ff-doctor'

[ -f /usr/share/doc/fzf/examples/key-bindings.zsh ] && source /usr/share/doc/fzf/examples/key-bindings.zsh
[ -f /usr/share/doc/fzf/examples/completion.zsh ] && source /usr/share/doc/fzf/examples/completion.zsh
[ -f /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ] && source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
[ -f /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ] && source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

command -v zoxide >/dev/null && eval "$(zoxide init zsh)"
command -v starship >/dev/null && eval "$(starship init zsh)"

[ -f ~/.ardupilot-venv/bin/activate ] && alias ardupilot-env='source ~/.ardupilot-venv/bin/activate'
alias cls='clear'
