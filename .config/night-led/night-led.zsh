# Night LED: prompt + black hole for zsh.
#   blackhole               show it again
#   night-led text|image    how it is animated (default: text)
#   night-led off|on        no black hole in new windows / bring it back
#   Works in iTerm2 and kitty. Remove the "night-led" line from ~/.zshrc to turn everything off.
[[ -o interactive ]] || return 0

typeset -g _nl_dir=${${(%):-%x}:A:h}
autoload -Uz add-zsh-hook vcs_info
zmodload zsh/datetime

# --- prompt -----------------------------------------------------------------
# Spaceship rebuilds PROMPT from its own hooks, so take those out.
precmd_functions=(${precmd_functions:#*spaceship*})
preexec_functions=(${preexec_functions:#*spaceship*})
chpwd_functions=(${chpwd_functions:#*spaceship*})

zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git:*' check-for-changes true
zstyle ':vcs_info:git:*' unstagedstr '%F{#ff4d4d}*'
zstyle ':vcs_info:git:*' stagedstr '%F{#ffa091}+'
zstyle ':vcs_info:git:*' formats '  %F{#8a4a50}git:%F{#ff9a90}%b%u%c%f'
zstyle ':vcs_info:git:*' actionformats '  %F{#8a4a50}git:%F{#ff9a90}%b%F{#ff4d4d} %a%u%c%f'

_nl_preexec() { typeset -g _nl_t0=$EPOCHREALTIME }
_nl_precmd() {
  vcs_info 2>/dev/null
  typeset -g _nl_took=''
  if [[ -n $_nl_t0 ]]; then
    local -i s=$(( EPOCHREALTIME - _nl_t0 ))
    if (( s >= 3600 )); then _nl_took="$((s/3600))h $((s%3600/60))m  "
    elif (( s >= 60 )); then _nl_took="$((s/60))m $((s%60))s  "
    elif (( s >= 2 )); then _nl_took="${s}s  "; fi
    unset _nl_t0
  fi
}
add-zsh-hook preexec _nl_preexec
add-zsh-hook precmd _nl_precmd

setopt prompt_subst
() {
  local host=''
  [[ -n $SSH_CONNECTION ]] && host='%F{#8a4a50}@%m'
  PROMPT=$'\n''%F{#7a1c24}╭─%f %B%F{#ff4d4d}✦ %n%b'$host'  %B%F{#f2f2f5}%~%b%f${vcs_info_msg_0_}'
  PROMPT+=$'\n''%F{#7a1c24}╰─%(?.%F{#ff4d4d}.%F{#ffa091}%? )❯%f '
  RPROMPT='%F{#8a4a50}${_nl_took}%F{#5c5c66}%T%f'
  PROMPT2='%F{#7a1c24}   …%f '
}

# --- black hole ---------------------------------------------------------------
zmodload zsh/system zsh/zselect
typeset -g _nl_fd= _nl_w=54 _nl_h=14
typeset -gi _nl_top=0 _nl_base=0 _nl_i=0 _nl_L=0 _nl_C=0

_nl_mode() { local m; [[ -r $_nl_dir/mode ]] && m=$(<$_nl_dir/mode); print -r -- ${m:-text} }

night-led() {
  case $1 in
    text|image|off) print -r -- $1 >| $_nl_dir/mode; [[ $1 == off ]] && _nl_stop || blackhole ;;
    on) print text >| $_nl_dir/mode; blackhole ;;
    *) print "night-led text | image | off | on   (now: $(_nl_mode))" ;;
  esac
}

# " · M4 Pro 12/16": chip, CPU cores / GPU cores.
_nl_chip() {
  [[ $OSTYPE == darwin* ]] || return 0
  local c="$(sysctl -n machdep.cpu.brand_string)" n=$(sysctl -n hw.physicalcpu) g
  g=$(ioreg -rc AGXAccelerator -d 1 2>/dev/null | sed -n 's/.*"gpu-core-count" = \([0-9]*\).*/\1/p' | head -1)
  print -rn -- " · ${c#Apple } $n${g:+/$g}"
}

# System facts, one per element of $reply.
_nl_facts() {
  local t
  if (( $+commands[fastfetch] )); then
    t=$(fastfetch -c $_nl_dir/info.jsonc --pipe false 2>/dev/null </dev/null)
    # drop cursor/line-wrap controls, keep colours
    t=${t//$'\e['[?][0-9]##[hl]/}
    t=${t//, [A-Za-z]## Thunderbolt[^\)]#/}  # port count in the Mac's name
    t=${t// \([0-9A-Z]##\) arm64}             # build number
    t=${t//\/Volumes\///}
    t=${t//(#b)(Mac[^$'\n'$'\e'\(]#\([^\)]#\))/$match[1]$(_nl_chip)}
    # fastfetch aligns values by absolute column: shift them to our column
    t=${t//(#b)$'\e['([0-9]##)G/$'\e['$(( match[1] + _nl_w + 2 ))G}
    reply=( "${(@f)t}" )
    (( $#reply > 4 )) && return
  fi
  local k=$'\e[38;2;214;44;50m' v=$'\e[0m' b
  reply=( $'\e[1;38;2;255;77;77m'"${(%):-%n@%m}$v" "${(l:22::─:):-}" )
  if [[ $OSTYPE == darwin* ]]; then
    b=$(sysctl -n kern.boottime)
    [[ $b =~ 'sec = ([0-9]+)' ]] && b=$match[1] || b=$EPOCHSECONDS
    reply+=( "${k}os        ${v}macOS $(sw_vers -productVersion)" "${k}host      ${v}$(sysctl -n hw.model)$(_nl_chip)"
      "${k}uptime    ${v}$(( (EPOCHSECONDS-b)/86400 ))d $(( (EPOCHSECONDS-b)%86400/3600 ))h"
      "${k}memory    ${v}$(( $(sysctl -n hw.memsize)/1073741824 )) GiB" )
    local -a d; local l
    for l in "${(@f)$(df -Hl 2>/dev/null)}"; do
      d=( ${=l} )
      [[ $d[1] == /dev/* && ( $d[9] == / || $d[9] == /Volumes/* ) ]] && reply+=( "${k}disk      ${v}${${(j: :)d[9,-1]}/#\/Volumes/}  $d[4] free / $d[2]" )
    done
  fi
}

# Row the cursor is on -> $REPLY (0 if the terminal does not answer).
_nl_row() {
  local r='' tty=$(stty -g </dev/tty 2>/dev/null)
  REPLY=0
  [[ -n $tty ]] || return
  stty -echo -icanon </dev/tty
  print -n '\e[6n' >/dev/tty
  read -r -s -d R -t 1 r </dev/tty
  stty $tty </dev/tty
  if [[ $r =~ $'^(.*)\e\\[([0-9]+);[0-9]+$' ]]; then
    REPLY=$match[2]
    [[ -n $match[1] && $match[1] != *[[:cntrl:]]* ]] && print -z -- "$match[1]"  # typed ahead
  fi
}

_nl_stop() {
  [[ -n $_nl_fd ]] || return 0
  zle -F $_nl_fd 2>/dev/null
  exec {_nl_fd}<&-
  _nl_fd= _nl_top=0
}

_nl_frame() {  # <first row>
  local -a rows; local out=$'\e7\e[?2026h'; local -i y
  rows=( "${(@f)_nl_frames[_nl_i % $#_nl_frames + 1]}" )
  for (( y = 1; y <= _nl_h; y++ )); do out+=$'\e['"$(( $1 + y - 1 ));1H$rows[y]"; done
  print -rn -- "$out"$'\e[?2026l\e8'
  _nl_i+=1
}

# Runs on every tick while the prompt waits. Stops as soon as the picture may
# have moved, so it never paints over other text.
_nl_tick() {
  emulate -L zsh
  local junk; local -i need=$(( _nl_base + 1 + BUFFERLINES ))
  if [[ -n $2 ]] || ! sysread -i $1 -s 4096 junk; then _nl_stop; return; fi
  [[ $LASTWIDGET == *complet* ]] && need+=${_lastcomp[list_lines]:-0}
  if (( need > LINES || LINES != _nl_L || COLUMNS != _nl_C )); then _nl_stop; return; fi
  _nl_frame $_nl_top
}

_nl_watch_exec() {
  [[ -n $_nl_fd && $1 == *(clear|reset|blackhole|night-led)* ]] && _nl_stop
  return 0
}
_nl_watch_cmd() {
  [[ -n $_nl_fd ]] || return 0
  _nl_row
  _nl_base=$REPLY
  # the prompt takes three more rows
  (( _nl_base > _nl_top + _nl_h - 1 && _nl_base + 2 <= LINES )) || _nl_stop
  return 0
}
_nl_clear() { _nl_stop; zle .clear-screen }
zle -N clear-screen _nl_clear
add-zsh-hook preexec _nl_watch_exec
add-zsh-hook precmd _nl_watch_cmd

blackhole() {
  emulate -L zsh -o extended_glob
  [[ -t 0 && -t 1 ]] || return 0
  local mode=$(_nl_mode); [[ $mode == off ]] && mode=text
  [[ $mode == image && ( $TERM_PROGRAM != iTerm.app || ! -r $_nl_dir/art.iterm ) ]] && mode=text
  _nl_stop
  if (( COLUMNS < _nl_w || LINES < _nl_h + 4 )); then print "blackhole: the window must be at least ${_nl_w}x$(( _nl_h + 4 ))"; return 0; fi
  typeset -ga _nl_frames
  local -a reply match mbegin mend; local REPLY; local -i n=$_nl_h y pad=0
  (( $#_nl_frames )) || _nl_frames=( "${(@ps:\f:)$(<$_nl_dir/frames.txt)}" )
  (( COLUMNS >= _nl_w + 30 )) && _nl_facts
  (( $#reply > LINES - 5 )) && reply=( "${(@)reply[1,LINES-5]}" )
  (( $#reply > n )) && n=$#reply
  (( pad = (n - _nl_h) / 2 ))
  repeat $(( (n - $#reply) / 2 )) reply=( '' "${reply[@]}" )
  repeat $n print
  _nl_row
  local -i top=$(( REPLY - n ))
  print -n "\e[?7l\e[${n}A"
  for (( y = 1; y <= n; y++ )); do print -r -- $'\r\e['"$(( _nl_w + 3 ))G${reply[y]}"$'\e[0m'; done
  print -n '\e[?7h'
  if [[ $mode == image && -r $_nl_dir/art.iterm ]]; then
    print -n "\e7\e[$(( n - pad ))A\r"; cat $_nl_dir/art.iterm; print -n '\e8'
  elif (( top > 0 )); then
    _nl_top=$(( top + pad )) _nl_i=0 _nl_L=LINES _nl_C=COLUMNS
    _nl_frame $_nl_top
    exec {_nl_fd}< <(zmodload zsh/zselect; while :; do zselect -t 7; print . || exit; done 2>/dev/null)
    zle -F $_nl_fd _nl_tick
  fi
  return 0
}

if [[ ( $TERM_PROGRAM == iTerm.app || $TERM == xterm-kitty ) && -z $TMUX$SSH_CONNECTION && $SHLVL -le 1 && -z $_nl_shown && $(_nl_mode) != off ]]; then
  _nl_shown=1
  blackhole
fi
true

# --- pause the black hole while the window is not focused -------------------
typeset -gi _nl_blur=0
functions[_nl_tick_play]=$functions[_nl_tick]
_nl_tick() {
  if (( _nl_blur )) && [[ -z $2 ]]; then
    local junk
    sysread -i $1 -s 4096 junk || _nl_stop
  else
    _nl_tick_play "$@"
  fi
}
_nl_focus_in()  { _nl_blur=0 }
_nl_focus_out() { _nl_blur=1 }
zle -N _nl_focus_in
zle -N _nl_focus_out
for _nl_km in emacs viins vicmd; do
  bindkey -M $_nl_km '\e[I' _nl_focus_in
  bindkey -M $_nl_km '\e[O' _nl_focus_out
done
unset _nl_km
_nl_focus_on()  { _nl_blur=0; [[ -n $_nl_fd ]] && print -n '\e[?1004h'; return 0 }
_nl_focus_off() { print -n '\e[?1004l' }
add-zsh-hook precmd _nl_focus_on
add-zsh-hook preexec _nl_focus_off

# --- coloured output ----------------------------------------------------------
# Addresses, sizes and states in network and system commands. Only on screen:
# pipes and files get plain text. Interactive commands are left alone.
() {
  local c
  if (( $+commands[grc] )); then
    for c in df dig findmnt free ifconfig lsblk lsof mount nmap ping ping6 ps ss traceroute traceroute6 whois; do
      (( $+commands[$c] )) && functions[$c]="grc --colour=auto ${commands[$c]} \"\$@\""
    done
    # On macOS these two lose output when grc starts them, so pipe instead.
    for c in arp:ifconfig netstat:netstat; do
      (( $+commands[${c%%:*}] )) && functions[${c%%:*}]="
        [[ -t 1 ]] || { ${commands[${c%%:*}]} \"\$@\"; return }
        ${commands[${c%%:*}]} \"\$@\" | grcat conf.${c#*:}
        return \$pipestatus[1]"
    done
  fi
  [[ $OSTYPE == linux* ]] && alias ip='ip -color=auto'
  return 0
}
