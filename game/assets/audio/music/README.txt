CONQUESTLANDS — DROP-IN MUSIC GUIDE (Google Flow / Lyria)

Drop your rendered music files directly into this folder (game/assets/audio/music/)
using these exact base filenames (supported extensions: .mp3, .ogg, or .wav):

  menu_theme.mp3      (Main Menu & Lobby loop)
  battle_theme.mp3    (In-Match arena soundtrack loop)
  victory_theme.mp3   (Match Complete screen music)

Notes:
- AudioManager automatically detects .ogg, .mp3, or .wav for each track key and loops it.
- After dropping new music files into this folder, run:
    powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1
  to pack the updated music into build/windows/Conquestlands.exe.
