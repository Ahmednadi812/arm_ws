#!/usr/bin/env python3
import os
import threading

from flask import Flask, jsonify
import rclpy
from rclpy.action import ActionClient
from rclpy.node import Node

from arm_msgs.action import ArmTask


app = Flask(__name__)

_ros_node = None
_action_client = None


def send_task_goal(task_number: int):
    """Send an ArmTask goal asynchronously to the /task_server action server."""
    if _action_client is None or _ros_node is None:
        return False, "ROS 2 action client not initialized"

    if not _action_client.wait_for_server(timeout_sec=1.0):
        return False, "Action server /task_server not available"

    goal = ArmTask.Goal()
    goal.task_number = int(task_number)
    _action_client.send_goal_async(goal)
    return True, f"Dispatched task {task_number}"


@app.route("/status", methods=["GET"])
def status():
    server_ready = _action_client is not None and _action_client.server_is_ready()
    return jsonify({"status": "ok", "task_server_ready": server_ready})


@app.route("/task/<int:task_number>", methods=["POST"])
def trigger_task(task_number: int):
    if task_number not in (0, 1, 2, 3):
        return jsonify({"ok": False, "error": "task_number must be 0, 1, 2, or 3"}), 400
    ok, message = send_task_goal(task_number)
    code = 200 if ok else 503
    return jsonify({"ok": ok, "message": message, "task_number": task_number}), code


def _register_optional_alexa_handlers():
    """Register Alexa Skill handlers when ask_sdk_core & flask_ask_sdk are installed."""
    try:
        from ask_sdk_core.skill_builder import SkillBuilder
        from ask_sdk_core.dispatch_components import (
            AbstractRequestHandler,
            AbstractExceptionHandler,
        )
        from ask_sdk_core.utils import is_request_type, is_intent_name
        from flask_ask_sdk.skill_adapter import SkillAdapter
    except ImportError:
        if _ros_node is not None:
            _ros_node.get_logger().info(
                "Optional ask_sdk_core / flask_ask_sdk not installed; HTTP API (/status, /task/<n>) enabled."
            )
        return

    class LaunchRequestHandler(AbstractRequestHandler):
        def can_handle(self, handler_input):
            return is_request_type("LaunchRequest")(handler_input)

        def handle(self, handler_input):
            send_task_goal(0)
            return (
                handler_input.response_builder
                .speak("Hi, how can I help?")
                .ask("Hi, how can I help?")
                .response
            )

    class PickIntentHandler(AbstractRequestHandler):
        def can_handle(self, handler_input):
            return is_intent_name("PickIntent")(handler_input)

        def handle(self, handler_input):
            send_task_goal(1)
            return handler_input.response_builder.speak("Ok, I'm moving").response

    class SleepIntentHandler(AbstractRequestHandler):
        def can_handle(self, handler_input):
            return is_intent_name("SleepIntent")(handler_input)

        def handle(self, handler_input):
            send_task_goal(2)
            return handler_input.response_builder.speak("Ok, see you later").response

    class WakeIntentHandler(AbstractRequestHandler):
        def can_handle(self, handler_input):
            return is_intent_name("WakeIntent")(handler_input)

        def handle(self, handler_input):
            send_task_goal(0)
            return handler_input.response_builder.speak("Hi, I am ready").response

    class AllExceptionHandler(AbstractExceptionHandler):
        def can_handle(self, handler_input, exception):
            return True

        def handle(self, handler_input, exception):
            return (
                handler_input.response_builder
                .speak("Sorry, I didn't understand that. Please try again.")
                .response
            )

    skill_builder = SkillBuilder()
    skill_builder.add_request_handler(LaunchRequestHandler())
    skill_builder.add_request_handler(PickIntentHandler())
    skill_builder.add_request_handler(SleepIntentHandler())
    skill_builder.add_request_handler(WakeIntentHandler())
    skill_builder.add_exception_handler(AllExceptionHandler())

    skill_adapter = SkillAdapter(
        skill=skill_builder.create(),
        skill_id="amzn1.ask.skill.arm_ws",
        app=app,
    )
    skill_adapter.register(app=app, route="/")


def main():
    global _ros_node, _action_client

    rclpy.init()
    _ros_node = Node("alexa_interface")
    _ros_node.declare_parameter("port", int(os.environ.get("ARM_REMOTE_PORT", "5000")))
    port = int(_ros_node.get_parameter("port").value)
    _action_client = ActionClient(_ros_node, ArmTask, "task_server")

    _register_optional_alexa_handlers()

    spin_thread = threading.Thread(
        target=lambda: rclpy.spin(_ros_node),
        daemon=True,
    )
    spin_thread.start()

    try:
        app.run(host="0.0.0.0", port=port, use_reloader=False)
    finally:
        _ros_node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
