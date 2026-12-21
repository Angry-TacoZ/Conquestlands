CONQUESTLANDS — DROP-IN MUSIC GUIDE (Google Flow / Lyria)

Supported filenames in this folder (game/assets/audio/music/; .ogg, .mp3, or .wav):

  menu_theme.mp3      [INSTALLED] Main Menu & Lobby loop
  explore_theme.ogg   [INSTALLED] Calm out-of-combat gathering/building loop
  combat_theme.ogg    [INSTALLED] Dynamic battle music triggered when attacking or under attack
  victory_theme.ogg   (Match Complete screen music)

Notes:
- AudioManager automatically detects .ogg, .mp3, or .wav for each track key and loops it.
- combat_theme dynamically crossfades over explore_theme whenever you attack (spear/bow/siege/steal) or take damage, and fades back to explore_theme after 12s without combat.
- After dropping new music files into this folder, run:
    powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1
  to pack the updated music into build/windows/Conquestlands.exe.
