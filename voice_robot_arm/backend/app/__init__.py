"""VoiceRobotArm backend package."""

import sys
from pathlib import Path


_BACKEND_DIR = Path(__file__).resolve().parents[1]
_WORKSPACE_ROOT = _BACKEND_DIR.parent

for _path in (_BACKEND_DIR, _WORKSPACE_ROOT):
    _path_str = str(_path)
    if _path_str not in sys.path:
        sys.path.insert(0, _path_str)
