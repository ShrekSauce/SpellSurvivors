# Look presets (colour grading)

Files: `look_presets.gd` (LookPresets: environments, sun, post params), `look_post.gdshader`
(vignette, grain, quantise, split-tone; one texture read), `look_compare.tscn/.gd` (harness).

## Compare
    godot --path . --position -10000,-10000 res://look/look_compare.tscn -- \
      --look=grounded|dusk|storybook|current --shot=shots/look_grounded.png --showcase --seed=7
(main.gd consumes --shot/--showcase/--seed; the screenshot includes the post layer.)

## Wiring into arena.gd
At the end of `Arena._ready()` add:

    LookPresets.apply(self, "grounded")   # or "dusk" / "storybook"

`apply` finds the arena's WorldEnvironment and DirectionalLight3D, swaps the Environment and
sun (rotation, colour, energy, blur), and adds a `CanvasLayer` named `LookPost` (layer 1) holding a
full-rect `ColorRect` with a ShaderMaterial on `look_post.gdshader`. If the HUD should stay
ungraded, give the HUD CanvasLayer a layer above 1 (or set LookPost.layer = -1 is NOT enough, since
screen_tex reads everything drawn below it). "grounded" has grain 0 and a faint vignette.
Env resources can also be saved as .tres from `LookPresets.make(name).env`.
