# Writes the slow, rarely changing parts of shell startup to one file, which .zprofile and .zshrc
# then just read. .zprofile runs this by itself when something it depends on is newer than the cache.
# To force it: rm ~/.cache/zsh/startup-*.zsh

_startup_cache_build() {
    emulate -L zsh
    setopt extended_glob null_glob
    local env_out=$1 init_out=$2 brew=$3
    local -a dirs keep
    local -A winner have
    local d f c changed java

    # Every opt/*/bin used to go on PATH (400+ folders), though nearly all of their commands are also
    # in $brew/bin. Keep only the folders needed for every command to still resolve to the same file.
    # Highest priority first: opt/*/bin, then gnubin, each in reverse alphabetical order.
    dirs=($brew/opt/*/bin(On) $brew/opt/*/libexec/gnubin(On))
    for d in $dirs; do
        for f in $d/*(-*); do
            c=${f:t}
            (( ${+winner[$c]} )) || winner[$c]=$d
        done
    done
    keep=()
    while :; do
        changed=0
        have=()
        for d in $keep $brew/bin $brew/sbin; do
            for f in $d/*(-*); do
                (( ${+have[${f:t}]} )) || have[${f:t}]=${f:A}
            done
        done
        for c in ${(k)winner}; do
            d=$winner[$c]
            if [[ ${have[$c]} != ${${:-$d/$c}:A} ]] && (( ! ${keep[(Ie)$d]} )); then
                keep+=($d)
                changed=1
            fi
        done
        # back to priority order
        keep=(${dirs:*keep})
        (( changed )) || break
    done

    java=$(/usr/libexec/java_home 2>/dev/null)

    local -a man
    man=($brew/opt/*/share/man/man1(On) $brew/opt/*/libexec/gnuman(On))

    local -a bins
    bins=($HOME/bin(-/) $HOME/bin/**/*(/))

    mkdir -p ${env_out:h}
    {
        print -r -- "_cached_path=(${(j: :)${(@q)keep}})"
        print -r -- "_cached_manpath=(${(j: :)${(@q)man}})"
        print -r -- "_cached_java=${(q)java}"
        print -r -- "_cached_bin_dirs=(${(j: :)${(@q)bins}})"
        (( $+commands[gdircolors] )) && gdircolors ~/.dircolors
    } > $env_out.$$ && command mv -f $env_out.$$ $env_out

    {
        (( $+commands[atuin] )) && atuin init zsh
        (( $+commands[zoxide] )) && zoxide init zsh
    } > $init_out.$$ && command mv -f $init_out.$$ $init_out
    zcompile $init_out 2>/dev/null
    zcompile $env_out 2>/dev/null
}
