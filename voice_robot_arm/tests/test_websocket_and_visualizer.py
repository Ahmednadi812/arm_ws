"""Tests for WebSocket state sync, Three.js visualizer hosting, and URDF joint limits."""

import math

from fastapi.testclient import TestClient
import httpx
from pydantic import SecretStr
import pytest
from starlette.websockets import WebSocketDisconnect

from app.adapters.external_adapter import ExternalRobotAdapter
from app.config import Settings
from app.main import create_app


def test_visualizer_and_static_threejs_assets_are_served(client: TestClient) -> None:
    html_resp = client.get("/visualizer")
    assert html_resp.status_code == 200
    assert "text/html" in html_resp.headers["content-type"]
    assert "window.updateRobotState" in html_resp.text
    assert "window.resetCamera" in html_resp.text
    assert "SIMULATION MODE" in html_resp.text
    assert "HARDWARE TELEMETRY LIVE" in html_resp.text
    assert "HARDWARE ADAPTER UNCONFIGURED" in html_resp.text

    three_js = client.get("/static/sim_viewer/three.min.js")
    assert three_js.status_code == 200
    assert len(three_js.content) > 100_000

    orbit_js = client.get("/static/sim_viewer/OrbitControls.js")
    assert orbit_js.status_code == 200
    assert "OrbitControls" in orbit_js.text

    control_app = client.get("/app")
    assert control_app.status_code == 200
    assert "text/html" in control_app.headers["content-type"]
    assert "/visualizer?embedded=1" in control_app.text
    assert "/robot/estop/reset" in control_app.text
    for task_cmd in ("WAKE_UP", "PICK_OBJECT", "PLACE_OBJECT", "SLEEP"):
        assert task_cmd in control_app.text


def test_websocket_requires_authentication(client: TestClient) -> None:
    with pytest.raises(WebSocketDisconnect):
        with client.websocket_connect("/ws/simulator"):
            pass

    with pytest.raises(WebSocketDisconnect):
        with client.websocket_connect(
            "/ws/simulator",
            headers={"Authorization": "Bearer wrong-token"},
        ):
            pass


def test_websocket_streams_initial_and_live_joint_updates(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    with client.websocket_connect("/ws/simulator", headers=auth_headers) as ws:
        initial_msg = ws.receive_json()
        assert initial_msg["type"] == "state_snapshot"
        data = initial_msg["data"]
        assert data["is_simulated"] is True
        assert data["execution_mode"] == "SIMULATION"
        assert len(data["joint_states"]) == 5
        joints_by_name = {j["name"]: j for j in data["joint_states"]}
        assert joints_by_name["joint_1"]["position_rad"] == 0.0
        assert joints_by_name["joint_4"]["position_rad"] == -1.05
        assert joints_by_name["joint_5"]["position_rad"] == 1.05

        ws.send_json({"type": "ping"})
        pong = ws.receive_json()
        assert pong["type"] == "pong"

        # Execute MOVE_LEFT via REST and confirm WebSocket receives EXECUTING & COMPLETED updates
        resp = client.post(
            "/command",
            headers=auth_headers,
            json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
        )
        assert resp.status_code == 200

        seen_states = []
        for _ in range(3):
            msg = ws.receive_json()
            if msg["type"] == "state_snapshot":
                seen_states.append(msg["data"])
                if msg["data"]["motion_state"] == "IDLE" and msg["data"]["last_command"] == "MOVE_LEFT":
                    break

        assert seen_states
        latest = seen_states[-1]
        latest_joints = {j["name"]: j for j in latest["joint_states"]}
        assert latest_joints["joint_1"]["position_rad"] == 0.35
        assert latest["last_command"] == "MOVE_LEFT"


def test_simulator_clamps_joints_within_verified_urdf_limits(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    for _ in range(8):
        resp = client.post(
            "/command",
            headers=auth_headers,
            json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
        )
        assert resp.status_code == 200

    status_resp = client.get("/robot/status", headers=auth_headers)
    joints = {j["name"]: j for j in status_resp.json()["joint_states"]}
    assert joints["joint_1"]["position_rad"] <= round(math.pi / 2.0, 4)
    assert joints["joint_1"]["position_rad"] == round(math.pi / 2.0, 4)

    # Confirm default settings keep simulation active and hardware disabled
    default_settings = Settings(api_auth_token=SecretStr("x"))
    assert default_settings.robot_adapter_mode == "simulator"
    assert default_settings.enable_hardware_mode is False


def test_websocket_streams_external_bridge_updates_and_disconnects() -> None:
    poll_count = 0

    def handler(request: httpx.Request) -> httpx.Response:
        nonlocal poll_count
        if request.url.path == "/status":
            poll_count += 1
            if poll_count == 1:
                return httpx.Response(
                    200,
                    json={
                        "connected": True,
                        "hardware_connected": True,
                        "motion_state": "IDLE",
                        "gripper_state": "OPEN",
                        "emergency_stopped": False,
                        "physical_estop_verified": True,
                        "last_command": None,
                        "joint_states": [
                            {
                                "name": "joint_1",
                                "position_rad": 0.0,
                                "min_rad": -1.5708,
                                "max_rad": 1.5708,
                                "axis": "Z",
                            }
                        ],
                    },
                )
            if poll_count == 2:
                return httpx.Response(
                    200,
                    json={
                        "connected": True,
                        "hardware_connected": True,
                        "motion_state": "IDLE",
                        "gripper_state": "OPEN",
                        "emergency_stopped": False,
                        "physical_estop_verified": True,
                        "last_command": "MOVE_LEFT",
                        "joint_states": [
                            {
                                "name": "joint_1",
                                "position_rad": 0.35,
                                "min_rad": -1.5708,
                                "max_rad": 1.5708,
                                "axis": "Z",
                            }
                        ],
                    },
                )
            raise httpx.ConnectError("bridge down", request=request)
        return httpx.Response(404)

    settings = Settings(
        environment="testing",
        api_auth_token=SecretStr("test-token-value"),
        robot_adapter_mode="external",
        enable_hardware_mode=True,
        external_robot_base_url="http://bridge.test:8100",
        external_robot_token=SecretStr("bridge-secret"),
        simulator_default_delay_seconds=0.0,
    )
    app = create_app(settings)
    app.state.ws_external_poll_interval_seconds = 0.02
    app.state.robot_adapter = ExternalRobotAdapter(
        "http://bridge.test:8100",
        "bridge-secret",
        transport=httpx.MockTransport(handler),
    )

    headers = {"Authorization": "Bearer test-token-value"}
    with TestClient(app) as client:
        with client.websocket_connect("/ws/simulator", headers=headers) as ws:
            snap1 = ws.receive_json()
            assert snap1["type"] == "state_snapshot"
            assert snap1["data"]["execution_mode"] == "HARDWARE"
            assert snap1["data"]["is_simulated"] is False
            assert snap1["data"]["joint_states"][0]["position_rad"] == 0.0

            snap2 = ws.receive_json()
            assert snap2["type"] == "state_snapshot"
            assert snap2["data"]["last_command"] == "MOVE_LEFT"
            assert snap2["data"]["joint_states"][0]["position_rad"] == 0.35

            snap3 = ws.receive_json()
            assert snap3["type"] == "state_snapshot"
            assert snap3["data"]["connected"] is False
            assert snap3["data"]["motion_state"] == "DISCONNECTED"
