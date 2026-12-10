# Sexy Fish ergonomics: abbreviations, C quick-run, extract, mkcd, fzf+bat preview
if status is-interactive
    abbr -a gs 'git status -sb'
    abbr -a ga 'git add -A'
    abbr -a gc 'git commit -m'
    abbr -a gp 'git push'
    abbr -a doc 'ff-doctor'
    abbr -a play 'ff-play'
    abbr -a fd 'fdfind'
    abbr -a .. 'cd ..'
    abbr -a ... 'cd ../..'

    set -gx FZF_DEFAULT_OPTS "--color=bg+:#1e1b4b,fg+:#f8fafc,hl:#7dd3fc,hl+:#a78bfa,pointer:#7dd3fc,marker:#34d399,prompt:#a78bfa"
    if type -q fdfind
        set -gx FZF_DEFAULT_COMMAND 'fdfind --type f --hidden --follow --exclude .git'
    end
    if type -q batcat
        set -gx FZF_CTRL_T_OPTS "--preview 'batcat --color=always --style=numbers --line-range=:120 {}'"
    end
end

function mkcd --description "Create directory and cd into it"
    mkdir -p $argv[1]; and cd $argv[1]
end

function crun --description "Compile and run a C file fast"
    set -l src $argv[1]
    set -l out (string replace -r '\.c$' '' -- "$src")
    gcc -Wall -Wextra -g "$src" -o "$out" -lm; and ./"$out" $argv[2..-1]
end

function extract --description "Extract any archive"
    switch $argv[1]
        case '*.tar.bz2' '*.tbz2'
            tar xjf $argv[1]
        case '*.tar.gz' '*.tgz'
            tar xzf $argv[1]
        case '*.tar.xz' '*.txz'
            tar xJf $argv[1]
        case '*.zip'
            unzip $argv[1]
        case '*.gz'
            gunzip $argv[1]
        case '*.tar'
            tar xf $argv[1]
        case '*'
            echo "Desteklenmeyen arsiv: $argv[1]"
    end
end
