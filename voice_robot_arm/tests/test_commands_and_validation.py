"""Tests for command allowlist validation, execution, history, and idempotency."""

from fastapi.testclient import TestClient


def test_commands_catalog_lists_provisional_commands(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    response = client.get("/commands", headers=auth_headers)
    assert response.status_code == 200
    body = response.json()
    assert "provisional" in body["provisional_notice"].lower()
    command_names = {item["command"] for item in body["supported_commands"]}
    assert {
        "MOVE_LEFT",
        "MOVE_RIGHT",
        "OPEN_GRIPPER",
        "CLOSE_GRIPPER",
        "WAKE_UP",
        "PICK_OBJECT",
        "PLACE_OBJECT",
        "SLEEP",
        "STOP",
    }.issubset(command_names)
    assert len(command_names) == 14


def test_valid_commands_complete_and_update_simulator_state(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    move_resp = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "MOVE_LEFT", "parameters": {}, "language": "en"},
    )
    assert move_resp.status_code == 200
    move_body = move_resp.json()
    assert move_body["status"] == "COMPLETED"
    assert move_body["is_simulated"] is True
    assert move_body["hardware_connected"] is False

    close_resp = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "CLOSE_GRIPPER", "parameters": {}, "language": "ar"},
    )
    assert close_resp.status_code == 200
    close_body = close_resp.json()
    assert close_body["status"] == "COMPLETED"
    assert close_body["language"] == "ar"

    status_resp = client.get("/robot/status", headers=auth_headers)
    assert status_resp.status_code == 200
    robot_status = status_resp.json()
    assert robot_status["gripper_state"] == "CLOSED"
    assert robot_status["simulated_pose"]["x"] == -0.25
    assert robot_status["last_command"] == "CLOSE_GRIPPER"

    lookup_resp = client.get(
        f"/commands/{close_body['command_id']}", headers=auth_headers
    )
    assert lookup_resp.status_code == 200
    assert lookup_resp.json()["command_id"] == close_body["command_id"]


def test_unknown_and_malformed_commands_are_rejected(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    unknown = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "UNKNOWN_COMMAND", "parameters": {}, "language": "en"},
    )
    assert unknown.status_code == 422
    assert unknown.json()["error_code"] == "UNKNOWN_COMMAND"

    disallowed_params = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "MOVE_LEFT", "parameters": {"joint_angles": [45, 90]}},
    )
    assert disallowed_params.status_code == 422
    assert disallowed_params.json()["error_code"] == "DISALLOWED_PARAMETERS"

    extra_field = client.post(
        "/command",
        headers=auth_headers,
        json={"command": "MOVE_LEFT", "raw_script": "motor.move(999)"},
    )
    assert extra_field.status_code == 422
    assert extra_field.json()["error_code"] == "MALFORMED_REQUEST"


def test_idempotency_prevents_duplicate_motion_and_flags_conflict(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    payload = {
        "command": "MOVE_RIGHT",
        "parameters": {},
        "language": "en",
        "request_id": "req-dedup-001",
    }
    first = client.post("/command", headers=auth_headers, json=payload)
    assert first.status_code == 200
    assert first.json()["duplicate_replay"] is False

    replay = client.post("/command", headers=auth_headers, json=payload)
    assert replay.status_code == 200
    assert replay.json()["duplicate_replay"] is True
    assert replay.json()["command_id"] == first.json()["command_id"]

    # Confirm pose only shifted once (+0.25, not +0.50)
    status_resp = client.get("/robot/status", headers=auth_headers)
    assert status_resp.json()["simulated_pose"]["x"] == 0.25

    conflict = client.post(
        "/command",
        headers=auth_headers,
        json={
            "command": "MOVE_LEFT",
            "parameters": {},
            "language": "en",
            "request_id": "req-dedup-001",
        },
    )
    assert conflict.status_code == 409
    assert conflict.json()["error_code"] == "IDEMPOTENCY_CONFLICT"


def test_task_commands_execute_and_preserve_mimic_constraints(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    expected = [
        ("WAKE_UP", "OPEN", -0.7),
        ("PICK_OBJECT", "CLOSED", 0.0),
        ("PLACE_OBJECT", "OPEN", -0.7),
        ("SLEEP", "CLOSED", 0.0),
    ]
    for command_name, expected_gripper, expected_j4 in expected:
        resp = client.post(
            "/command",
            headers=auth_headers,
            json={"command": command_name, "parameters": {}, "language": "en"},
        )
        assert resp.status_code == 200
        body = resp.json()
        assert body["status"] == "COMPLETED"
        assert body["command"] == command_name
        assert body["is_simulated"] is True

        status_resp = client.get("/robot/status", headers=auth_headers)
        assert status_resp.status_code == 200
        status_body = status_resp.json()
        assert status_body["last_command"] == command_name
        assert status_body["gripper_state"] == expected_gripper
        joints = {j["name"]: j for j in status_body["joint_states"]}
        assert joints["joint_4"]["position_rad"] == expected_j4
        assert joints["joint_5"]["position_rad"] == -expected_j4
        assert joints["joint_5"]["mimic_of"] == "joint_4"
