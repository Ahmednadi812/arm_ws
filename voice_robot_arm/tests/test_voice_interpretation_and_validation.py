"""Tests for Phase 4 bilingual voice interpretation and non-executing validation."""

from fastapi.testclient import TestClient


def test_interpret_english_and_egyptian_arabic_without_executing(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    en_resp = client.post(
        "/command/interpret",
        headers=auth_headers,
        json={"transcript": "Move the arm to the left", "language": "en"},
    )
    assert en_resp.status_code == 200
    en_body = en_resp.json()
    assert en_body["interpretation_status"] == "VALID"
    assert en_body["command"] == "MOVE_LEFT"
    assert en_body["backend_validated"] is True
    assert en_body["is_simulated"] is True

    ar_resp = client.post(
        "/command/interpret",
        headers=auth_headers,
        json={"transcript": "افتح الماسك", "language": "ar"},
    )
    assert ar_resp.status_code == 200
    ar_body = ar_resp.json()
    assert ar_body["interpretation_status"] == "VALID"
    assert ar_body["command"] == "OPEN_GRIPPER"
    assert ar_body["backend_validated"] is True

    egy_resp = client.post(
        "/command/interpret",
        headers=auth_headers,
        json={"transcript": "لف شمال", "language": "ar"},
    )
    assert egy_resp.status_code == 200
    assert egy_resp.json()["command"] == "MOVE_LEFT"

    # Task-level commands (Arabic + English + task number)
    task_cases = [
        ("امسك القلم", "ar", "PICK_OBJECT"),
        ("التقط القلم", "ar", "PICK_OBJECT"),
        ("تاسك 1", "ar", "PICK_OBJECT"),
        ("سيب القلم", "ar", "PLACE_OBJECT"),
        ("حط القلم", "ar", "PLACE_OBJECT"),
        ("اصحى", "ar", "WAKE_UP"),
        ("weekup", "en", "WAKE_UP"),
        ("task 0", "en", "WAKE_UP"),
        ("نيم الذراع", "ar", "SLEEP"),
        ("تاسك 2", "ar", "SLEEP"),
        ("امسك", "ar", "CLOSE_GRIPPER"),
        ("grip pen", "en", "PICK_OBJECT"),
        ("grip pin", "en", "PICK_OBJECT"),
        ("grab pin", "en", "PICK_OBJECT"),
        ("grab a pen", "en", "PICK_OBJECT"),
        ("grip my pin", "en", "PICK_OBJECT"),
        ("امسك قلم", "ar", "PICK_OBJECT"),
        ("drop pin", "en", "PLACE_OBJECT"),
        ("release the pin", "en", "PLACE_OBJECT"),
        ("سيب قلم", "ar", "PLACE_OBJECT"),
        ("grip", "en", "CLOSE_GRIPPER"),
        ("open grapper", "en", "OPEN_GRIPPER"),
        ("close grabber", "en", "CLOSE_GRIPPER"),
        ("please open the griper", "en", "OPEN_GRIPPER"),
        ("افتح الجرابر", "ar", "OPEN_GRIPPER"),
        ("عايزك تقفل الكريبر", "ar", "CLOSE_GRIPPER"),
        ("امسك الألم", "ar", "PICK_OBJECT"),
        ("move write", "en", "MOVE_RIGHT"),
        ("move forwad", "en", "MOVE_FORWARD"),
    ]
    for phrase, lang, expected_cmd in task_cases:
        task_resp = client.post(
            "/command/interpret",
            headers=auth_headers,
            json={"transcript": phrase, "language": lang},
        )
        assert task_resp.status_code == 200
        assert task_resp.json()["interpretation_status"] == "VALID"
        assert task_resp.json()["command"] == expected_cmd

    grapper_resp = client.post(
        "/command/interpret",
        headers=auth_headers,
        json={"transcript": "open grapper", "language": "en"},
    )
    assert grapper_resp.status_code == 200
    assert grapper_resp.json()["normalized_transcript"] == "open gripper"

    # Confirm interpret never mutates simulator state or command history
    status_resp = client.get("/robot/status", headers=auth_headers)
    assert status_resp.json()["simulated_pose"]["x"] == 0.0
    assert status_resp.json()["last_command"] is None


def test_interpret_rejects_ambiguous_negated_unsupported_and_incomplete_phrases(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    cases = [
        ("move left and right", "en", "AMBIGUOUS"),
        ("افتح واقفل الماسك", "ar", "AMBIGUOUS"),
        ("do not open gripper", "en", "AMBIGUOUS"),
        ("rotate joint 2 45 degrees", "en", "UNSUPPORTED"),
        ("حرك المفصل 90 درجة", "ar", "UNSUPPORTED"),
        ("move", "en", "UNRECOGNIZED"),
        ("افتح", "ar", "UNRECOGNIZED"),
        ("   ", "en", "UNRECOGNIZED"),
    ]
    for transcript, lang, expected_status in cases:
        resp = client.post(
            "/command/interpret",
            headers=auth_headers,
            json={"transcript": transcript, "language": lang},
        )
        assert resp.status_code == 200
        body = resp.json()
        assert body["interpretation_status"] == expected_status
        assert body["command"] is None
        assert body["backend_validated"] is False
        assert body["explanation"]


def test_validate_endpoint_uses_allowlist_without_executing(
    client: TestClient, auth_headers: dict[str, str]
) -> None:
    valid_resp = client.post(
        "/command/validate",
        headers=auth_headers,
        json={
            "command": "CLOSE_GRIPPER",
            "parameters": {},
            "language": "ar",
            "source": "voice",
        },
    )
    assert valid_resp.status_code == 200
    assert valid_resp.json()["valid"] is True
    assert valid_resp.json()["command"] == "CLOSE_GRIPPER"

    # Simulator must remain unchanged until /command is explicitly confirmed
    status_resp = client.get("/robot/status", headers=auth_headers)
    assert status_resp.json()["gripper_state"] == "OPEN"

    invalid_resp = client.post(
        "/command/validate",
        headers=auth_headers,
        json={"command": "ROTATE_BASE_45", "parameters": {}, "language": "en"},
    )
    assert invalid_resp.status_code == 422
    assert invalid_resp.json()["error_code"] == "UNKNOWN_COMMAND"

    param_resp = client.post(
        "/command/validate",
        headers=auth_headers,
        json={"command": "MOVE_LEFT", "parameters": {"degrees": 30}, "language": "en"},
    )
    assert param_resp.status_code == 422
    assert param_resp.json()["error_code"] == "DISALLOWED_PARAMETERS"
