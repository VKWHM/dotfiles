# Copy file from kali container to local
function cf() {
  local src=$1
  local dst=$2
  if [ -z $src ] || [ -z $dst ]; then
    echo "Usage: ct <remote source> <local destination>"
    return 1
  fi
  rsync -ave 'ssh -p 55000' attacker@localhost:$src $dst
}

# Copy file from local to kali container
function ct() {
  local src=$1
  local dst=$2
  if [ -z $src ] || [ -z $dst ]; then
    echo "Usage: ct <local source> <remote destination>"
    return 1
  fi
  rsync -ave 'ssh -p 55000' $src attacker@localhost:$dst
}

# Docker create kali container function
function skc() {
  local name="$(echo -e $1 | tr -d '[:space:]')"
  shift
  if [ -z $name ]; then
    echo "Usage: skc <container name> [<docker run options>]"
    return 1
  fi
  docker run -dtP --rm --expose 22 -p 4445:4445 -p 4444:4444 -p 53:53 $@ --name "$name" --hostname "$name" -v kali-usr:/usr -v kali-var:/var -v kali-etc:/etc -v kali-attacker:/home/attacker kalilinux/kali-rolling /bin/bash && docker exec -u root $name /usr/local/sbin/startup
  echo "Container '$name' is running. You can connect via ssh $(docker port $name 22 | cut -d ":" -f 2) port."
}

# find or create build directory and build cmake project
# Find or create build directory and build cmake project
build() {
  local variable=true

  # Check if a 'build' directory exists
  for file in $(ls); do
    if [ "$file" = "build" ]; then
      cd "$file" || return 1
      break
    fi
  done

  # If in 'build' directory, clean and rebuild
  if [ "$(basename "$(pwd)")" = "build" ]; then
    local files=$(ls)
    if [ -n "$files" ]; then
      for file in $(ls); do
        rm -rf "$file"
      done
    fi
    variable=false
  else
    # Check if the current directory has CMakeLists.txt
    for file in $(ls); do
      if [ "$file" = "CMakeLists.txt" ]; then
        mkdir -p build
        cd build || return 1
        variable=false
        break
      fi
    done
  fi
  # No CMakeLists.txt found
  if $variable; then
    echo "[-] $(pwd) does not contain CMakeLists.txt!"
    return 1
  else
    cmake .. || {
      echo "[-] CMake configuration failed!"
      return 1
    }
    make || {
      echo "[-] Make failed!"
      return 1
    }
  fi
}

# Get operation system type
get_ostype() {
  case "$OSTYPE" in
  "darwin"*) echo "darwin" ;;
  *) echo "linux" ;;
  esac
}

# System appearance type
is_dark() {
  if [[ "$(get_ostype)" == "darwin" ]]; then
    defaults read -globalDomain AppleInterfaceStyle 2>/dev/null | grep -qE '^Dark'
    return $? # 1 => light, 0 => dark
  elif [[ ! -z "$WHM_APPEARANCE" ]]; then
    [[ "$WHM_APPEARANCE" == "Dark"* ]]
    return $?
  else
    return 0
  fi
}

# Extract archive dynamicly
extract() {
  if [ -z "$1" ]; then
    echo "Usage: extract <file name>.<> ..."
    return 1
  fi

  for n in $@; do
    if [ -f "$n" ]; then
      filepath="$(readlink -f "$n")"
      case "$n" in
      *.tar.bz2 | *.tar.gz | *.tar.xz | *.tbz2 | *.tgz | *.txz | *.tar)
        tar xvf "$filepath"
        ;;
      *.lzma)
        unlzma "$filepath"
        ;;
      *.bz2)
        bunzip2 "$filepath"
        ;;
      *.rar)
        unrar x -ad "$filepath"
        ;;
      *.gz)
        gunzip "$filepath"
        ;;
      *.zip)
        unzip "$filepath"
        ;;
      *.z)
        uncompress "$filepath"
        ;;
      *.7z | *.arj | *.cab | *.chm | *.deb | *.dmg | *.iso | *.lzh | *.msi | *.rpm | *.udf | *.wim | *.xar)
        7z x "$filepath"
        ;;
      *.xz)
        unxz "$filepath"
        ;;
      *)
        echo "[-] extract: '$n' - unknown archive method"
        return 1
        ;;
      esac
    else
      echo "[-] '$n' - file does not exist"
      return 1
    fi
  done
}

check_path() {
  [[ ":$PATH:" == *":$1:"* ]]
  return $?
}

export_path() {
  if ! check_path "$1"; then
    export PATH="$PATH:$1"
  fi
}

appendpath() {
  if [ -z "$1" ]; then
    echo "Usage: appendpath <path>"
    return 1
  fi

  if ! check_path "$1"; then
    echo "[*] '$1' adding to PATH"
    export PATH="$PATH:$1"
    if grep -qE "^export PATH=.*$1" ~/.zshrc; then
      echo "[*] '$1' already exists in .zshrc"
    else
      echo "export PATH=\$PATH:$1" >>~/.zshrc
      echo "[+] '$1' added to .zshrc"
    fi
  fi
}

_ask_copilot_explain() {
  local prompt="${BUFFER:0:$CURSOR}"
  gh copilot explain "$prompt"
  zle redisplay
}

tp() {
  local dir_path=""
  local dir_name="$1"
  if [[ -z "$dir_name" ]]; then
    echo "Usage: tp <project directory>"
    return 1
  fi
  if [[ -d $dir_name ]]; then
    dir_path="$(realpath "$dir_name")"
    dir_name="$(basename "$dir_path")"
  elif dir_path=$(zoxide query "$dir_name" 2>/dev/null); then
    dir_name="$(basename "$dir_path")"
  else
    echo "[-] Directory '$dir_name' not found in zoxide"
    return 1
  fi
  if [[ -n "$REX_SESSION" || "$OSTYPE" == darwin* && -z "$TMUX" ]]; then
    "${REX_BIN_DIR:+$REX_BIN_DIR/}rex" do worktree_go "path=$dir_path"
    return $?
  fi
  local session_name="$dir_name"
  cd "$dir_path" || return 1
  if [ -n "$TMUX" ]; then
    # Already inside tmux
    if tmux has-session -t "$session_name" 2>/dev/null; then
      tmux switch-client -t "$session_name"
    else
      tmux new-session -ds "$session_name"
      tmux switch-client -t "$session_name"
    fi
  else
    # Not inside tmux
    if tmux has-session -t "$session_name" 2>/dev/null; then
      tmux attach -t "$session_name"
    else
      tmux new-session -s "$session_name"
    fi
  fi
  cd -
}

# Generate shell commands from a description using pi, then prompt before executing
pi_run() {
  local desc="$*"
  if [ -z "$desc" ]; then
    echo "Usage: pi_run <description of work>"
    return 1
  fi

  local sys="You are a precise shell command generator. Given a task description, output ONLY raw executable shell commands. No markdown code fences, no explanations, no commentary, no backticks. One command per line. Output nothing else."

  echo "[*] Generating commands for: $desc"

  local output
  output=$(pi -p --no-session --thinking off --system-prompt "$sys" "$desc" 2>/dev/null) || {
    echo "[-] pi failed to generate commands."
    return 1
  }

  # Extract commands, stripping markdown fences if present
  local cmds
  cmds=$(printf '%s\n' "$output" | sed -n '/^```/,/^```/{/^```/d;p;}')
  if [ -z "$cmds" ]; then
    cmds=$(printf '%s\n' "$output" | sed '/^```/d')
  fi
  cmds=$(printf '%s\n' "$cmds" | sed '/^[[:space:]]*$/d')

  if [ -z "$cmds" ]; then
    echo "[-] No commands generated."
    return 1
  fi

  echo "[*] Proposed commands:"
  echo "----------------------------------------"
  printf '%s\n' "$cmds"
  echo "----------------------------------------"
  printf "[?] Execute these commands? [y/N] "

  local ans
  read -r ans </dev/tty
  if [[ "$ans" =~ ^[Yy]$ ]]; then
    echo "[*] Executing..."
    local tmp
    tmp=$(mktemp)
    printf '%s\n' "$cmds" >"$tmp"
    bash "$tmp"
    local rc=$?
    rm -f "$tmp"
    return $rc
  fi

  echo "[*] Cancelled."
  return 0
}

# Renew IP address from DHCP server
iprenew() {
  local iface=$1
  local os_type=$(get_ostype)

  if [ -z "$iface" ]; then
    if [ "$os_type" == "darwin" ]; then
      iface=$(route get default 2>/dev/null | awk '/interface/ {print $2}')
    else
      iface=$(ip route show default 2>/dev/null | awk '/default/ { for(i=1;i<=NF;i++) if($i=="dev") print $(i+1) }' | head -n 1)
    fi
  fi

  if [ -z "$iface" ]; then
    echo "[-] Could not detect default interface. Please provide one."
    return 1
  fi

  echo "[*] Renewing IP for interface: $iface"

  if [ "$os_type" == "darwin" ]; then
    sudo ipconfig set "$iface" DHCP
  else
    if command -v dhclient &>/dev/null; then
      sudo dhclient -r "$iface" && sudo dhclient -v "$iface"
    elif command -v dhcpcd &>/dev/null; then
      sudo dhcpcd -k "$iface" && sudo dhcpcd "$iface"
    else
      echo "[-] No supported DHCP client found (checked dhclient and dhcpcd)."
      return 1
    fi
  fi
}
