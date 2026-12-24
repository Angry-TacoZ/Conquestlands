# Villager source meshes

Edit the two villager Blender files in this folder. The head geometry uses [MPFB 2.0.18](https://github.com/makehumancommunity/mpfb2/tree/v2.0.18) core meshes and morphs under [CC0](https://static.makehumancommunity.org/about/license.html). The garments, accessories, eyes and hair are custom geometry. No MPFB code or runtime library ships with the game.

Keep the six Body_ object names, applied transforms and rest pose. Leave TeamAccentPrimary and TeamAccentDeep on team trim. Use Blender 5.2 in background mode with `--factory-startup --python tools/generate_survivor_character.py` from the repository root. It appends these meshes, adds the articulated arms and armor, binds the shared skeleton and exports the game GLBs. Reimport the game in Godot before checking the lineup. The game swaps trim materials by name and hides Body_Hair under helmets.
