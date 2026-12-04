[[ -o interactive && -n $REX_BLOCK ]] || return 0
(( ${+functions[_whm_rex_preexec]} )) && return 0

autoload -Uz add-zsh-hook
zmodload zsh/datetime

_whm_rex_hex() {
  emulate -L zsh
  local LC_ALL=C
  local value=$1 byte
  local -i i
  REPLY=
  for (( i = 1; i <= ${#value}; ++i )); do
    printf -v byte '%02x' "'${value[i]}"
    REPLY+=$byte
  done
}

_whm_rex_link() {
  printf '\033]8;;https://whm.invalid/rex-history/%s\033\\ \033]8;;\033\\' "$1"
}

_whm_rex_mark() {
  _whm_rex_link "$1"
  printf '\r\n'
}

_whm_rex_preexec() {
  [[ $1 == ' '* && -o histignorespace ]] && return 0
  local LC_ALL=C REPLY command=$1
  local -i index part=0
  # Use the end marker as the newline after partial command output.
  if [[ -o promptsp ]]; then
    typeset -g _whm_rex_restore_prompt_sp=1
    unsetopt PROMPT_SP
  fi
  typeset -g _whm_rex_command_id="$$_${EPOCHREALTIME//./}_$HISTCMD"
  if (( ${#command} <= 16384 )); then
    for (( index = 1; index <= ${#command}; index += 512 )); do
      _whm_rex_hex "${command[index,index+511]}"
      _whm_rex_link "part/$_whm_rex_command_id/$((++part))/$REPLY"
    done
  fi
  _whm_rex_mark "start/$_whm_rex_command_id/$part"
}

_whm_rex_precmd() {
  if [[ -z $_whm_rex_ready ]]; then
    typeset -g _whm_rex_ready=1
    _whm_rex_mark "ready/$$"
  elif [[ -n $_whm_rex_command_id ]]; then
    _whm_rex_mark "end/$_whm_rex_command_id"
    unset _whm_rex_command_id
    if [[ -n $_whm_rex_restore_prompt_sp ]]; then
      setopt PROMPT_SP
      unset _whm_rex_restore_prompt_sp
    fi
  fi
}

_whm_rex_insert() {
  emulate -L zsh
  local encoded escaped byte text
  local -i i
  zle .bracketed-paste encoded || return
  [[ $encoded != *[^0-9a-f]* ]] && (( ${#encoded} % 2 == 0 && ${#encoded} <= 32768 )) || return 1
  for (( i = 1; i <= ${#encoded}; i += 2 )); do
    byte=${encoded[i,i+1]}
    [[ $byte != 00 ]] || return 1
    escaped+="\\x$byte"
  done
  printf -v text '%b' "$escaped"
  LBUFFER+=$text
}

_whm_rex_bind_insert() {
  local keymap
  for keymap in emacs viins vicmd; do
    bindkey -M "$keymap" $'\e[987~' _whm_rex_insert
  done
}

zle -N _whm_rex_insert
_whm_rex_bind_insert
zvm_after_init_commands+=(_whm_rex_bind_insert)
add-zsh-hook preexec _whm_rex_preexec
add-zsh-hook precmd _whm_rex_precmd
