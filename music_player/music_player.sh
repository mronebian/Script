#!/usr/bin/env bash

MUSIC_DIR="$HOME/Music"
SOCKET="/tmp/mpvsocket_$$"

# 查找所有音乐
mapfile -t SONGS < <(find "$MUSIC_DIR" -type f \( -iname "*.flac" -o -iname "*.mp3" -o -iname "*.m4a" -o -iname "*.wav" \) | sort)

if [[ ${#SONGS[@]} -eq 0 ]]; then
  echo "❌ 没有音乐文件在 $MUSIC_DIR"
  exit 1
fi

# fzf 选择歌曲
pick_song() {
  printf "%s\n" "${SONGS[@]}" |
    sed "s|$MUSIC_DIR/||" |
    fzf --reverse --height=40% --prompt="选择歌曲 > "
}

# mpv 控制
send_cmd() {
  echo "$1" | socat - "$SOCKET" >/dev/null 2>&1
}

# 播放某首
play_song() {
  local index="$1"
  SONG="${SONGS[$index]}"
  NAME=$(basename "$SONG")

  clear
  tput civis # 隐藏光标

  # 启动 mpv（后台）
  mpv --no-video --input-ipc-server="$SOCKET" "$SONG" >/dev/null 2>&1 &
  MPV_PID=$!

  while kill -0 $MPV_PID 2>/dev/null; do
    tput cup 0 0
    echo "🎵 正在播放：$NAME"
    echo "────────────────────────────────────────────"
    echo "[p] 暂停/播放   [n] 下一首    [b] 上一首"
    echo "[h/←] 快退5s    [l/→] 快进5s"
    echo "[+] 音量+5      [-] 音量-5"
    echo "[q] 返回选择界面"
    echo

    read -rsn1 -t 0.1 key
    case "$key" in
    p | " ")
      send_cmd '{ "command": ["cycle", "pause"] }'
      ;;
    n)
      send_cmd '{ "command": ["stop"] }'
      tput cnorm
      return 1
      ;;
    b)
      send_cmd '{ "command": ["stop"] }'
      tput cnorm
      return 2
      ;;
    q)
      send_cmd '{ "command": ["stop"] }'
      tput cnorm
      return 0
      ;;
    h) # 快退 5s
      send_cmd '{ "command": ["seek", -5, "relative"] }'
      ;;
    $'\e')
      read -rsn2 -t 0.01 rest
      case "$rest" in
      "[D") send_cmd '{ "command": ["seek", -5, "relative"] }' ;; # 左箭头
      "[C") send_cmd '{ "command": ["seek", 5, "relative"] }' ;;  # 右箭头
      esac
      ;;
    l) # 快进 5s
      send_cmd '{ "command": ["seek", 5, "relative"] }'
      ;;
    "+")
      send_cmd '{ "command": ["add", "volume", 5] }'
      ;;
    "-")
      send_cmd '{ "command": ["add", "volume", -5] }'
      ;;
    esac
  done

  # 自然播放完，视为下一首
  tput cnorm
  return 1
}

# 主控制循环
while true; do
  CHOICE=$(pick_song) || exit 0
  FULL="$MUSIC_DIR/$CHOICE"

  for i in "${!SONGS[@]}"; do
    [[ "${SONGS[$i]}" == "$FULL" ]] && INDEX="$i"
  done

  while true; do
    play_song "$INDEX"
    status=$?
    case "$status" in
    1) INDEX=$(((INDEX + 1) % ${#SONGS[@]})) ;;
    2) INDEX=$(((INDEX - 1 + ${#SONGS[@]}) % ${#SONGS[@]})) ;;
    0) break ;;
    esac
  done
done
