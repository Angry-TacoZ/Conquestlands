# Rengar

His favorite seat, kept for him in Cobalt village.

In Blender 5.2 open Rengar.blend in Material Preview or Rendered mode. Select Rengar_Rig in the Outliner. Press Space to see Curl, the default 4.8-second roll onto his side. Sleep holds that pose with breathing and an ear twitch. In Godot he starts in Rest, curls up, sleeps and reverses Curl to sit up again. On alternate rests the 144-frame Fold action curls one front paw underneath the wrist and releases it before Curl. Press E near the front of the chair to start Play, a 96-frame reach, even while asleep. The toy is animated by Godot. The chair and cat export separately with aligned origins at cushion level. Raise both 0.55 m from the floor.

To rebuild from the project root run Blender in background mode with --factory-startup --python tools/generate_rengar.py. Append -- --movie for the 408 preview frames in build/feet_frames at 30 fps. Rengar.mp4 shows the paw fold and curl. Cobalt.mp4 shows the string interaction and nap in Godot. The procedural fur texture is packed. No source photos or recordings are needed.

The current likeness is shown in face.png, seat.png, likeness.jpg and likeness.mp4. Rengar.mp4, Cobalt.mp4, asleep.jpg and ingame.jpg document the earlier rig iteration.
