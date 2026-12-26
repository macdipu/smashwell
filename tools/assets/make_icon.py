"""Makes one menu icon: a white drawing on a clear background, which the app gives its colour.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_icon.py -- --type pause --out build/assets

--type all makes the 20 icons at once. The drawings are in lib/icons.py. Nothing in them is left to
chance, so the seed of the manifest changes nothing.
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import icon_file  # noqa: E402
import icons  # noqa: E402

icon_file.main(__file__, icons.DRAWINGS)
