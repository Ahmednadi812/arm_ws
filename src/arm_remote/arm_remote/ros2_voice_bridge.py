#!/usr/bin/env python3
"""Authenticated ROS 2 HTTP bridge implementing voice_robot_arm/docs/BRIDGE_API.md."""

import hmac
import math
import os
from pathlib import Path
import threading
import time
from typing import Any

from arm_msgs.action import ArmTask
from builtin_interfaces.msg import Duration
from control_msgs.action import FollowJointTrajectory
from flask import Flask, jsonify, request
import rclpy
from rclpy.action import ActionClient
from rclpy.executors import MultiThreadedExecutor
from rclpy.node import Node
from sensor_msgs.msg import JointState
from trajectory_msgs.msg import JointTrajectoryPoint

HALF_PI = math.pi / 2.0
JOINT_BASE_STEP_RAD = 0.35
JOINT_ARM_STEP_RAD = 0.25
OPEN_GRIPPER_RAD = -1.05
CLOSED_GRIPPER_RAD = 0.0
JOINT_STATE_STALE_SECONDS = float(os.environ.get("VOICE_BRIDGE_STALE_SECONDS", "30.0"))

TASK_COMMAND_MAP = {
    "WAKE_UP": 0,
    "PICK_OBJECT": 1,
    "SLEEP": 2,
    "PLACE_OBJECT": 3,
}

TASK_FALLBACK_POSES = {
    0: ([0.0, 0.0, 0.0], -0.7),
    1: ([-1.14, -0.6, -0.07], 0.0),
    2: ([-1.57, 0.0, -0.9], 0.0),
    3: ([0.7, -0.45, -0.25], -0.7),
}

ALLOWED_COMMANDS = frozenset(
    {
        "MOVE_LEFT",
        "MOVE_RIGHT",
        "MOVE_UP",
        "MOVE_DOWN",
        "MOVE_FORWARD",
        "MOVE_BACKWARD",
        "OPEN_GRIPPER",
        "CLOSE_GRIPPER",
        "HOME",
        "WAKE_UP",
        "PICK_OBJECT",
        "PLACE_OBJECT",
        "SLEEP",
        "STOP",
    }
)

def _clamp(value: float, low: float, high: float) -> float:
    return max(low, min(high, value))


def _candidate_env_paths() -> list[Path]:
    candidates: list[Path] = []
    explicit = os.environ.get("VOICE_ROBOT_ARM_ENV_FILE", "").strip()
    if explicit:
        candidates.append(Path(explicit))

    for base in (Path.cwd(), Path.home() / "arm_ws", *Path(__file__).resolve().parents):
        candidates.append(base / "voice_robot_arm" / ".env.hardware")
        candidates.append(base / "voice_robot_arm" / ".env")

    seen: set[Path] = set()
    unique: list[Path] = []
    for item in candidates:
        resolved = item.resolve() if item.exists() else item
        if resolved not in seen:
            seen.add(resolved)
            unique.append(item)
    return unique


def _load_bridge_token() -> str:
    env_token = os.environ.get("EXTERNAL_ROBOT_TOKEN", "").strip()
    if env_token:
        return env_token

    for env_path in _candidate_env_paths():
        if env_path.is_file():
            with env_path.open("r", encoding="utf-8") as handle:
                for raw_line in handle:
                    line = raw_line.strip()
                    if not line or line.startswith("#") or "=" not in line:
                        continue
                    key, value = line.split("=", 1)
                    if key.strip() == "EXTERNAL_ROBOT_TOKEN":
                        return value.strip().strip('"').strip("'")
    return ""


class Ros2VoiceBridgeNode(Node):
    """ROS 2 node bridging /joint_states and FollowJointTrajectory actions to HTTP."""

    def __init__(self) -> None:
        super().__init__("ros2_voice_bridge")

        self.declare_parameter("host", os.environ.get("VOICE_BRIDGE_HOST", "127.0.0.1"))
        self.declare_parameter("port", int(os.environ.get("VOICE_BRIDGE_PORT", "8100")))

        self._lock = threading.Lock()
        self._exec_lock = threading.Lock()
        self._cancel_event = threading.Event()

        self._joint_positions = {
            "joint_1": 0.0,
            "joint_2": 0.0,
            "joint_3": 0.0,
            "joint_4": 0.0,
        }
        self._last_joint_state_wall: float | None = None
        self._emergency_stopped = False
        self._active_command_id: str | None = None
        self._last_command: str | None = None
        self._active_controller: str | None = None
        self._active_goal_handle: Any = None
        self._command_records: dict[str, dict[str, Any]] = {}

        self._joint_sub = self.create_subscription(
            JointState, "/joint_states", self._joint_state_cb, 10
        )
        self._arm_client = ActionClient(
            self, FollowJointTrajectory, "/arm_controller/follow_joint_trajectory"
        )
        self._gripper_client = ActionClient(
            self, FollowJointTrajectory, "/gripper_controller/follow_joint_trajectory"
        )
        self._task_client = ActionClient(self, ArmTask, "/task_server")

    def _joint_state_cb(self, msg: JointState) -> None:
        with self._lock:
            for name, pos in zip(msg.name, msg.position):
                if name in self._joint_positions:
                    self._joint_positions[name] = float(pos)
            self._last_joint_state_wall = time.monotonic()

    def is_connected(self) -> bool:
        with self._lock:
            last_seen = self._last_joint_state_wall
        if last_seen is None or (time.monotonic() - last_seen) > JOINT_STATE_STALE_SECONDS:
            return False
        arm_ok = self._arm_client.server_is_ready() or self._arm_client.wait_for_server(timeout_sec=0.2)
        gripper_ok = self._gripper_client.server_is_ready() or self._gripper_client.wait_for_server(timeout_sec=0.2)
        return arm_ok and gripper_ok

    def get_status_payload(self) -> dict[str, Any]:
        connected = self.is_connected()
        with self._lock:
            positions = dict(self._joint_positions)
            last_seen = self._last_joint_state_wall
            estop = self._emergency_stopped
            active_cmd = self._active_command_id
            last_cmd = self._last_command

        j1 = round(positions["joint_1"], 4)
        j2 = round(positions["joint_2"], 4)
        j3 = round(positions["joint_3"], 4)
        j4 = round(positions["joint_4"], 4)
        j5 = round(-j4, 4)

        if not connected:
            motion_state = "DISCONNECTED"
        elif estop:
            motion_state = "STOPPED"
        elif active_cmd is not None:
            motion_state = "EXECUTING"
        else:
            motion_state = "IDLE"

        if last_seen is None:
            gripper_state = "UNKNOWN"
        elif j4 <= -0.35:
            gripper_state = "OPEN"
        else:
            gripper_state = "CLOSED"

        warnings: list[str] = []
        if not connected:
            warnings.append("Waiting for /joint_states and controller action servers.")
        if estop:
            warnings.append("Software emergency stop is latched until /estop/reset.")

        return {
            "connected": connected,
            "hardware_connected": connected,
            "motion_state": motion_state,
            "gripper_state": gripper_state,
            "emergency_stopped": estop,
            "physical_estop_verified": False,
            "active_command_id": active_cmd,
            "last_command": last_cmd,
            "joint_states": [
                {
                    "name": "joint_1",
                    "position_rad": j1,
                    "min_rad": round(-HALF_PI, 4),
                    "max_rad": round(HALF_PI, 4),
                    "axis": "Z",
                    "mimic_of": None,
                },
                {
                    "name": "joint_2",
                    "position_rad": j2,
                    "min_rad": round(-HALF_PI, 4),
                    "max_rad": round(HALF_PI, 4),
                    "axis": "X",
                    "mimic_of": None,
                },
                {
                    "name": "joint_3",
                    "position_rad": j3,
                    "min_rad": round(-HALF_PI, 4),
                    "max_rad": round(HALF_PI, 4),
                    "axis": "X",
                    "mimic_of": None,
                },
                {
                    "name": "joint_4",
                    "position_rad": j4,
                    "min_rad": round(-HALF_PI, 4),
                    "max_rad": 0.0,
                    "axis": "Z",
                    "mimic_of": None,
                },
                {
                    "name": "joint_5",
                    "position_rad": j5,
                    "min_rad": 0.0,
                    "max_rad": round(HALF_PI, 4),
                    "axis": "Z",
                    "mimic_of": "joint_4",
                },
            ],
            "model_notice": "Live telemetry from the ROS 2 bridge.",
            "warnings": warnings,
        }

    def trigger_stop(self, reason: str, request_id: str) -> dict[str, Any]:
        with self._lock:
            self._emergency_stopped = True
            self._cancel_event.set()
            interrupted = self._active_command_id
            goal_handle = self._active_goal_handle
            active_ctrl = self._active_controller
            positions = dict(self._joint_positions)

        if goal_handle is not None:
            try:
                goal_handle.cancel_goal_async()
            except Exception as exc:  # noqa: BLE001
                self.get_logger().warning(f"Failed to cancel active goal: {exc}")

        if active_ctrl == "task_server":
            if self._arm_client.server_is_ready():
                self._send_hold_trajectory(
                    self._arm_client,
                    ["joint_1", "joint_2", "joint_3"],
                    [positions["joint_1"], positions["joint_2"], positions["joint_3"]],
                )
            if self._gripper_client.server_is_ready():
                self._send_hold_trajectory(
                    self._gripper_client,
                    ["joint_4"],
                    [positions["joint_4"]],
                )
        elif active_ctrl == "arm" and self._arm_client.server_is_ready():
            self._send_hold_trajectory(
                self._arm_client,
                ["joint_1", "joint_2", "joint_3"],
                [positions["joint_1"], positions["joint_2"], positions["joint_3"]],
            )
        elif active_ctrl == "gripper" and self._gripper_client.server_is_ready():
            self._send_hold_trajectory(
                self._gripper_client,
                ["joint_4"],
                [positions["joint_4"]],
            )

        connected = self.is_connected()
        return {
            "status": "STOPPED",
            "hardware_connected": connected,
            "emergency_stopped": True,
            "physical_estop_verified": False,
            "interrupted_command_id": interrupted,
            "message": f"Emergency stop latched; motion halted ({reason}).",
            "request_id": request_id,
        }

    def _send_hold_trajectory(
        self, client: ActionClient, joint_names: list[str], positions: list[float]
    ) -> None:
        goal = FollowJointTrajectory.Goal()
        goal.trajectory.joint_names = joint_names
        point = JointTrajectoryPoint()
        point.positions = positions
        point.time_from_start = Duration(sec=0, nanosec=50_000_000)
        goal.trajectory.points = [point]
        try:
            client.send_goal_async(goal)
        except Exception as exc:  # noqa: BLE001
            self.get_logger().warning(f"Hold trajectory dispatch failed: {exc}")

    def reset_estop(self) -> dict[str, Any]:
        with self._lock:
            self._emergency_stopped = False
            self._cancel_event.clear()
        return self.get_status_payload()

    def get_command_record(self, command_id: str) -> dict[str, Any] | None:
        with self._lock:
            record = self._command_records.get(command_id)
            return dict(record) if record is not None else None

    def _store_record(self, command_id: str, record: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            self._command_records[command_id] = dict(record)
        return record

    def execute_command(self, body: dict[str, Any]) -> tuple[int, dict[str, Any]]:
        command_id = str(body.get("command_id") or "").strip()
        request_id = str(body.get("request_id") or "").strip()
        command = str(body.get("command") or "").strip().upper()
        parameters = body.get("parameters")
        language = str(body.get("language") or "en")
        source = str(body.get("source") or "manual")

        if not command_id:
            return 422, {
                "error_code": "MALFORMED_REQUEST",
                "message": "command_id is required.",
            }

        existing = self.get_command_record(command_id)
        if existing is not None:
            return 200, existing

        if command not in ALLOWED_COMMANDS:
            return 422, {
                "error_code": "UNKNOWN_COMMAND",
                "message": f"Unsupported command: {command!r}",
            }

        if parameters is not None and parameters != {}:
            return 422, {
                "error_code": "DISALLOWED_PARAMETERS",
                "message": "Command parameters must be empty {}.",
            }

        if command == "STOP":
            stop_resp = self.trigger_stop("STOP command via /command", request_id)
            record = {
                "command_id": command_id,
                "request_id": request_id,
                "command": command,
                "language": language,
                "source": source,
                "status": "STOPPED",
                "hardware_connected": stop_resp["hardware_connected"],
                "message": stop_resp["message"],
                "error_code": None,
            }
            return 200, self._store_record(command_id, record)

        with self._lock:
            if self._emergency_stopped:
                return 409, {
                    "error_code": "EMERGENCY_STOP_ACTIVE",
                    "message": "Emergency stop is active. Reset E-stop before commanding.",
                }

        if not self.is_connected():
            return 503, {
                "error_code": "ROBOT_DISCONNECTED",
                "message": "ROS 2 controllers or /joint_states are unavailable.",
            }

        if not self._exec_lock.acquire(blocking=False):
            return 409, {
                "error_code": "ROBOT_BUSY",
                "message": "Another trajectory command is currently executing.",
            }

        try:
            with self._lock:
                if self._emergency_stopped:
                    return 409, {
                        "error_code": "EMERGENCY_STOP_ACTIVE",
                        "message": "Emergency stop is active. Reset E-stop before commanding.",
                    }
                self._cancel_event.clear()
                self._active_command_id = command_id
                self._last_command = command
                cur = dict(self._joint_positions)

            j1 = cur["joint_1"]
            j2 = cur["joint_2"]
            j3 = cur["joint_3"]

            if command in TASK_COMMAND_MAP:
                status, message, error_code = self._run_task(TASK_COMMAND_MAP[command])
                record = {
                    "command_id": command_id,
                    "request_id": request_id,
                    "command": command,
                    "language": language,
                    "source": source,
                    "status": status,
                    "hardware_connected": self.is_connected(),
                    "message": message,
                    "error_code": error_code,
                }
                return 200, self._store_record(command_id, record)

            if command == "MOVE_LEFT":
                target_joints = ["joint_1", "joint_2", "joint_3"]
                target_pos = [_clamp(j1 + JOINT_BASE_STEP_RAD, -HALF_PI, HALF_PI), j2, j3]
                duration_sec = 0.8
                ctrl = "arm"
                client = self._arm_client
            elif command == "MOVE_RIGHT":
                target_joints = ["joint_1", "joint_2", "joint_3"]
                target_pos = [_clamp(j1 - JOINT_BASE_STEP_RAD, -HALF_PI, HALF_PI), j2, j3]
                duration_sec = 0.8
                ctrl = "arm"
                client = self._arm_client
            elif command == "MOVE_UP":
                target_joints = ["joint_1", "joint_2", "joint_3"]
                target_pos = [j1, j2, _clamp(j3 + JOINT_ARM_STEP_RAD, -HALF_PI, HALF_PI)]
                duration_sec = 0.8
                ctrl = "arm"
                client = self._arm_client
            elif command == "MOVE_DOWN":
                target_joints = ["joint_1", "joint_2", "joint_3"]
                target_pos = [j1, j2, _clamp(j3 - JOINT_ARM_STEP_RAD, -HALF_PI, HALF_PI)]
                duration_sec = 0.8
                ctrl = "arm"
                client = self._arm_client
            elif command == "MOVE_FORWARD":
                target_joints = ["joint_1", "joint_2", "joint_3"]
                target_pos = [j1, _clamp(j2 - JOINT_ARM_STEP_RAD, -HALF_PI, HALF_PI), j3]
                duration_sec = 0.8
                ctrl = "arm"
                client = self._arm_client
            elif command == "MOVE_BACKWARD":
                target_joints = ["joint_1", "joint_2", "joint_3"]
                target_pos = [j1, _clamp(j2 + JOINT_ARM_STEP_RAD, -HALF_PI, HALF_PI), j3]
                duration_sec = 0.8
                ctrl = "arm"
                client = self._arm_client
            elif command == "HOME":
                target_joints = ["joint_1", "joint_2", "joint_3"]
                target_pos = [0.0, 0.0, 0.0]
                duration_sec = 1.2
                ctrl = "arm"
                client = self._arm_client
            elif command == "OPEN_GRIPPER":
                target_joints = ["joint_4"]
                target_pos = [OPEN_GRIPPER_RAD]
                duration_sec = 0.6
                ctrl = "gripper"
                client = self._gripper_client
            else:  # CLOSE_GRIPPER
                target_joints = ["joint_4"]
                target_pos = [CLOSED_GRIPPER_RAD]
                duration_sec = 0.6
                ctrl = "gripper"
                client = self._gripper_client

            status, message, error_code = self._run_trajectory(
                client, ctrl, target_joints, target_pos, duration_sec
            )
            record = {
                "command_id": command_id,
                "request_id": request_id,
                "command": command,
                "language": language,
                "source": source,
                "status": status,
                "hardware_connected": self.is_connected(),
                "message": message,
                "error_code": error_code,
            }
            return 200, self._store_record(command_id, record)
        finally:
            with self._lock:
                self._active_command_id = None
                self._active_controller = None
                self._active_goal_handle = None
            self._exec_lock.release()

    def _run_trajectory(
        self,
        client: ActionClient,
        controller_name: str,
        joint_names: list[str],
        positions: list[float],
        duration_sec: float,
    ) -> tuple[str, str, str | None]:
        goal = FollowJointTrajectory.Goal()
        goal.trajectory.joint_names = joint_names
        point = JointTrajectoryPoint()
        point.positions = [float(p) for p in positions]
        sec = int(duration_sec)
        nsec = int((duration_sec - sec) * 1_000_000_000)
        point.time_from_start = Duration(sec=sec, nanosec=nsec)
        goal.trajectory.points = [point]

        send_future = client.send_goal_async(goal)
        deadline = time.monotonic() + 55.0
        while not send_future.done():
            if self._cancel_event.is_set():
                return "STOPPED", "Motion aborted by emergency stop.", None
            if time.monotonic() > deadline:
                return "TIMED_OUT", "Timed out waiting for controller goal acceptance.", "BRIDGE_TIMEOUT"
            time.sleep(0.05)

        goal_handle = send_future.result()
        if goal_handle is None or not goal_handle.accepted:
            return "FAILED", f"Controller {controller_name}_controller rejected goal.", "CONTROLLER_REJECTED"

        with self._lock:
            self._active_controller = controller_name
            self._active_goal_handle = goal_handle

        result_future = goal_handle.get_result_async()
        while not result_future.done():
            if self._cancel_event.is_set():
                try:
                    goal_handle.cancel_goal_async()
                except Exception:  # noqa: BLE001
                    pass
                return "STOPPED", "Trajectory canceled by emergency stop.", None
            if time.monotonic() > deadline:
                try:
                    goal_handle.cancel_goal_async()
                except Exception:  # noqa: BLE001
                    pass
                return "TIMED_OUT", "Timed out waiting for trajectory execution.", "BRIDGE_TIMEOUT"
            time.sleep(0.05)

        if self._cancel_event.is_set():
            return "STOPPED", "Trajectory stopped by emergency stop.", None

        wrapped_result = result_future.result()
        if wrapped_result is None:
            return "FAILED", "No result returned from trajectory controller.", "CONTROLLER_ERROR"

        err_code = wrapped_result.result.error_code
        if err_code == 0:
            return "COMPLETED", f"Executed {controller_name} trajectory successfully.", None

        err_str = wrapped_result.result.error_string or f"error_code={err_code}"
        return "FAILED", f"Trajectory failed: {err_str}", "CONTROLLER_ERROR"

    def _run_task(self, task_number: int) -> tuple[str, str, str | None]:
        if self._task_client.server_is_ready():
            goal = ArmTask.Goal()
            goal.task_number = int(task_number)
            send_future = self._task_client.send_goal_async(goal)
            deadline = time.monotonic() + 55.0
            while not send_future.done():
                if self._cancel_event.is_set():
                    return "STOPPED", "Task aborted by emergency stop.", None
                if time.monotonic() > deadline:
                    return (
                        "TIMED_OUT",
                        "Timed out waiting for /task_server goal acceptance.",
                        "BRIDGE_TIMEOUT",
                    )
                time.sleep(0.05)

            goal_handle = send_future.result()
            if goal_handle is not None and goal_handle.accepted:
                with self._lock:
                    self._active_controller = "task_server"
                    self._active_goal_handle = goal_handle

                result_future = goal_handle.get_result_async()
                while not result_future.done():
                    if self._cancel_event.is_set():
                        try:
                            goal_handle.cancel_goal_async()
                        except Exception:  # noqa: BLE001
                            pass
                        return "STOPPED", "Task canceled by emergency stop.", None
                    if time.monotonic() > deadline:
                        try:
                            goal_handle.cancel_goal_async()
                        except Exception:  # noqa: BLE001
                            pass
                        return (
                            "TIMED_OUT",
                            "Timed out waiting for MoveIt task execution.",
                            "BRIDGE_TIMEOUT",
                        )
                    time.sleep(0.05)

                if self._cancel_event.is_set():
                    return "STOPPED", "Task stopped by emergency stop.", None

                wrapped = result_future.result()
                if wrapped is not None and wrapped.result.success:
                    return "COMPLETED", f"Executed MoveIt task {task_number} successfully.", None
                return "FAILED", f"MoveIt task {task_number} failed or aborted.", "CONTROLLER_ERROR"

        # Fallback if /task_server is unavailable: execute arm then gripper directly
        arm_pos, gripper_pos = TASK_FALLBACK_POSES[task_number]
        status, message, err = self._run_trajectory(
            self._arm_client, "arm", ["joint_1", "joint_2", "joint_3"], arm_pos, 1.2
        )
        if status != "COMPLETED":
            return status, message, err
        return self._run_trajectory(
            self._gripper_client, "gripper", ["joint_4"], [gripper_pos], 0.6
        )


def create_app(node: Ros2VoiceBridgeNode, expected_token: str) -> Flask:
    app = Flask(__name__)

    @app.before_request
    def _check_auth():
        if not expected_token:
            return (
                jsonify(
                    {
                        "error_code": "BRIDGE_AUTH_NOT_CONFIGURED",
                        "message": "EXTERNAL_ROBOT_TOKEN is not configured on the ROS 2 bridge.",
                    }
                ),
                503,
            )
        auth_header = request.headers.get("Authorization", "")
        if not auth_header.startswith("Bearer "):
            return (
                jsonify(
                    {
                        "error_code": "BRIDGE_AUTH_FAILED",
                        "message": "Missing Bearer token.",
                    }
                ),
                401,
            )
        provided = auth_header[len("Bearer ") :].strip()
        if not hmac.compare_digest(provided, expected_token):
            return (
                jsonify(
                    {
                        "error_code": "BRIDGE_AUTH_FAILED",
                        "message": "Invalid Bearer token.",
                    }
                ),
                401,
            )
        return None

    @app.route("/health", methods=["GET"])
    def health():
        return jsonify({"connected": node.is_connected()}), 200

    @app.route("/status", methods=["GET"])
    def status():
        return jsonify(node.get_status_payload()), 200

    @app.route("/command", methods=["POST"])
    def command():
        body = request.get_json(silent=True)
        if not isinstance(body, dict):
            return (
                jsonify(
                    {
                        "error_code": "MALFORMED_REQUEST",
                        "message": "JSON object body is required.",
                    }
                ),
                422,
            )
        code, payload = node.execute_command(body)
        return jsonify(payload), code

    @app.route("/commands/<command_id>", methods=["GET"])
    def get_command(command_id: str):
        record = node.get_command_record(command_id)
        if record is None:
            return (
                jsonify(
                    {
                        "error_code": "COMMAND_NOT_FOUND",
                        "message": f"Unknown command_id: {command_id}",
                    }
                ),
                404,
            )
        return jsonify(record), 200

    @app.route("/stop", methods=["POST"])
    def stop():
        body = request.get_json(silent=True) or {}
        reason = str(body.get("reason") or "Stop requested")
        request_id = str(body.get("request_id") or "")
        return jsonify(node.trigger_stop(reason, request_id)), 200

    @app.route("/estop/reset", methods=["POST"])
    def reset_estop():
        return jsonify(node.reset_estop()), 200

    return app


def main() -> None:
    rclpy.init()
    node = Ros2VoiceBridgeNode()
    host = str(node.get_parameter("host").value)
    port = int(node.get_parameter("port").value)
    token = _load_bridge_token()

    executor = MultiThreadedExecutor(num_threads=4)
    executor.add_node(node)
    spin_thread = threading.Thread(target=executor.spin, daemon=True)
    spin_thread.start()

    if not token:
        node.get_logger().warning(
            "EXTERNAL_ROBOT_TOKEN not found; bridge will fail-closed with 503 until configured."
        )
    else:
        node.get_logger().info(f"ROS 2 Voice Bridge listening on http://{host}:{port}")

    app = create_app(node, token)
    try:
        app.run(host=host, port=port, threaded=True, use_reloader=False)
    finally:
        executor.shutdown()
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
