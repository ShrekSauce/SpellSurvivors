#!/usr/bin/env python3
"""Records every base-spell preview clip (about 30 s each): python godot/tools/record_all_spell_clips.py [extra record_spell_clip.py flags].
Same as `python godot/tools/record_spell_clip.py` with no spell ids (see that file for the pipeline)."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import record_spell_clip
sys.argv = [sys.argv[0]] + sys.argv[1:]
record_spell_clip.main()
