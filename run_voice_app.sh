#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VOICE_DIR="$SCRIPT_DIR/voice_robot_arm"
BACKEND_DIR="$VOICE_DIR/backend"

# Isolate Python 3.11+ venv from ROS 2 Humble Python 3.10 PYTHONPATH
unset PYTHONPATH

if [ -x "$VOICE_DIR/.venv/bin/uvicorn" ]; then
  VENV_PY="$VOICE_DIR/.venv/bin/python"
  UVICORN_BIN="$VOICE_DIR/.venv/bin/uvicorn"
elif [ -x "$BACKEND_DIR/.venv/bin/uvicorn" ]; then
  VENV_PY="$BACKEND_DIR/.venv/bin/python"
  UVICORN_BIN="$BACKEND_DIR/.venv/bin/uvicorn"
else
  echo "Error: VoiceRobotArm virtualenv not found." >&2
  echo "Create a Python 3.11+ venv first:" >&2
  echo "  python3.11 -m venv \"$VOICE_DIR/.venv\"" >&2
  echo "  \"$VOICE_DIR/.venv/bin/pip\" install -r \"$BACKEND_DIR/requirements.txt\"" >&2
  exit 1
fi

if [ -f "$VOICE_DIR/.env.hardware" ]; then
  ENV_FILE="$VOICE_DIR/.env.hardware"
elif [ -f "$VOICE_DIR/.env" ]; then
  ENV_FILE="$VOICE_DIR/.env"
else
  ENV_FILE="$VOICE_DIR/.env.hardware"
  "$VENV_PY" - << PY
import secrets
from pathlib import Path

api_token = secrets.token_urlsafe(32)
bridge_token = secrets.token_urlsafe(32)
content = f"""APP_NAME="VoiceRobotArm Backend"
APP_VERSION=0.1.0
ENVIRONMENT=development

HOST=0.0.0.0
PORT=8000

API_AUTH_TOKEN={api_token}

ROBOT_ADAPTER_MODE=external
ENABLE_HARDWARE_MODE=true

COMMAND_TIMEOUT_SECONDS=5.0
HARDWARE_COMMAND_TIMEOUT_SECONDS=60.0
IDEMPOTENCY_TTL_SECONDS=300.0
MAX_HISTORY_ITEMS=100

SIMULATOR_DEFAULT_DELAY_SECONDS=0.05

EXTERNAL_ROBOT_BASE_URL=http://127.0.0.1:8100
EXTERNAL_ROBOT_TOKEN={bridge_token}
EXTERNAL_ROBOT_TIMEOUT_SECONDS=60.0

CORS_ALLOWED_ORIGINS=["http://localhost","http://127.0.0.1","http://127.0.0.1:8000","http://localhost:8000"]
"""
p = Path(r"$ENV_FILE")
p.write_text(content, encoding="utf-8")
p.chmod(0o600)
print(f"Generated default hardware env file at {p}")
PY
fi

API_TOKEN="$(grep -E '^API_AUTH_TOKEN=' "$ENV_FILE" | head -n1 | cut -d= -f2- | tr -d '"' | tr -d "'")"
echo "VoiceRobotArm Web UI: http://127.0.0.1:8000/app#token=${API_TOKEN}"

cd "$BACKEND_DIR"
exec "$UVICORN_BIN" app.main:app --host 0.0.0.0 --port 8000 --env-file "$ENV_FILE" --reload --reload-dir "$BACKEND_DIR/app"
