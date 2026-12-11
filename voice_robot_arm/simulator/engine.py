"""Pure-Python lightweight robot state machine simulator.

Simulates command execution, 5-DOF URDF-bounded joint state transitions,
delays, failures, disconnects, live subscriber updates, and immediate
emergency-stop interruption without ROS 2, Gazebo, or CoppeliaSim.
"""

import asyncio
from collections.abc import Callable

from app.adapters.base import (
    EmergencyStopActiveError,
    RobotAdapterError,
    RobotDisconnectedError,
)
from app.models.commands import (
    CommandRecord,
    CommandStatus,
    ExecutionMode,
    GripperState,
    JointStateInfo,
    ProvisionalCommandName,
    RobotMotionState,
    RobotStatusResponse,
    SimulatedWorkspacePose,
    SimulatorFaultUpdateRequest,
    StopResponse,
    ValidatedCommand,
    utc_now,
)
from simulator.models import (
    CLOSED_GRIPPER_RAD,
    HALF_PI,
    OPEN_GRIPPER_RAD,
    SimulatorFaultConfig,
    SimulatorState,
)


_POSE_STEP = 0.25
_JOINT_BASE_STEP_RAD = 0.35
_JOINT_ARM_STEP_RAD = 0.25


def _clamp(value: float, low: float, high: float) -> float:
    return round(max(low, min(high, value)), 4)


def _clamp_axis(value: float) -> float:
    return round(max(-1.0, min(1.0, value)), 3)


def _apply_motion(state: SimulatorState, command: ProvisionalCommandName) -> str:
    """Apply conceptual and URDF-bounded joint state transition."""
    transitions: dict[ProvisionalCommandName, Callable[[SimulatorState], str]] = {
        ProvisionalCommandName.MOVE_LEFT: _move_left,
        ProvisionalCommandName.MOVE_RIGHT: _move_right,
        ProvisionalCommandName.MOVE_UP: _move_up,
        ProvisionalCommandName.MOVE_DOWN: _move_down,
        ProvisionalCommandName.MOVE_FORWARD: _move_forward,
        ProvisionalCommandName.MOVE_BACKWARD: _move_backward,
        ProvisionalCommandName.OPEN_GRIPPER: lambda s: _set_gripper(
            s, GripperState.OPEN, OPEN_GRIPPER_RAD, "Simulated gripper opened."
        ),
        ProvisionalCommandName.CLOSE_GRIPPER: lambda s: _set_gripper(
            s, GripperState.CLOSED, CLOSED_GRIPPER_RAD, "Simulated gripper closed."
        ),
        ProvisionalCommandName.HOME: _go_home,
        ProvisionalCommandName.WAKE_UP: _wake_up,
        ProvisionalCommandName.PICK_OBJECT: _pick_object,
        ProvisionalCommandName.PLACE_OBJECT: _place_object,
        ProvisionalCommandName.SLEEP: _sleep_pose,
    }
    return transitions[command](state)


def _move_left(state: SimulatorState) -> str:
    state.x = _clamp_axis(state.x - _POSE_STEP)
    next_j1 = _clamp(state.joints.joint_1 + _JOINT_BASE_STEP_RAD, -HALF_PI, HALF_PI)
    at_limit = next_j1 == state.joints.joint_1
    state.joints.joint_1 = next_j1
    return (
        "Simulated base reached +90 deg left URDF joint_1 limit."
        if at_limit
        else "Simulated arm rotated left (joint_1)."
    )


def _move_right(state: SimulatorState) -> str:
    state.x = _clamp_axis(state.x + _POSE_STEP)
    next_j1 = _clamp(state.joints.joint_1 - _JOINT_BASE_STEP_RAD, -HALF_PI, HALF_PI)
    at_limit = next_j1 == state.joints.joint_1
    state.joints.joint_1 = next_j1
    return (
        "Simulated base reached -90 deg right URDF joint_1 limit."
        if at_limit
        else "Simulated arm rotated right (joint_1)."
    )


def _move_up(state: SimulatorState) -> str:
    state.z = _clamp_axis(state.z + _POSE_STEP)
    next_j3 = _clamp(state.joints.joint_3 + _JOINT_ARM_STEP_RAD, -HALF_PI, HALF_PI)
    at_limit = next_j3 == state.joints.joint_3
    state.joints.joint_3 = next_j3
    return (
        "Simulated upper arm reached +90 deg URDF joint_3 limit."
        if at_limit
        else "Simulated arm moved up (joint_3)."
    )


def _move_down(state: SimulatorState) -> str:
    state.z = _clamp_axis(state.z - _POSE_STEP)
    next_j3 = _clamp(state.joints.joint_3 - _JOINT_ARM_STEP_RAD, -HALF_PI, HALF_PI)
    at_limit = next_j3 == state.joints.joint_3
    state.joints.joint_3 = next_j3
    return (
        "Simulated upper arm reached -90 deg URDF joint_3 limit."
        if at_limit
        else "Simulated arm moved down (joint_3)."
    )


def _move_forward(state: SimulatorState) -> str:
    state.y = _clamp_axis(state.y + _POSE_STEP)
    next_j2 = _clamp(state.joints.joint_2 - _JOINT_ARM_STEP_RAD, -HALF_PI, HALF_PI)
    at_limit = next_j2 == state.joints.joint_2
    state.joints.joint_2 = next_j2
    return (
        "Simulated shoulder reached -90 deg forward URDF joint_2 limit."
        if at_limit
        else "Simulated arm moved forward (joint_2)."
    )


def _move_backward(state: SimulatorState) -> str:
    state.y = _clamp_axis(state.y - _POSE_STEP)
    next_j2 = _clamp(state.joints.joint_2 + _JOINT_ARM_STEP_RAD, -HALF_PI, HALF_PI)
    at_limit = next_j2 == state.joints.joint_2
    state.joints.joint_2 = next_j2
    return (
        "Simulated shoulder reached +90 deg backward URDF joint_2 limit."
        if at_limit
        else "Simulated arm moved backward (joint_2)."
    )


def _set_gripper(
    state: SimulatorState, target: GripperState, j4_rad: float, message: str
) -> str:
    state.gripper_state = target
    clamped_j4 = _clamp(j4_rad, -HALF_PI, 0.0)
    state.joints.joint_4 = clamped_j4
    state.joints.joint_5 = round(-clamped_j4, 4)
    return message


def _go_home(state: SimulatorState) -> str:
    state.x = 0.0
    state.y = 0.0
    state.z = 0.0
    state.joints.joint_1 = 0.0
    state.joints.joint_2 = 0.0
    state.joints.joint_3 = 0.0
    return "Simulated arm returned to home joint positions (joint_1..3 = 0 rad)."


def _wake_up(state: SimulatorState) -> str:
    state.x = 0.0
    state.y = 0.0
    state.z = 0.0
    state.joints.joint_1 = 0.0
    state.joints.joint_2 = 0.0
    state.joints.joint_3 = 0.0
    state.gripper_state = GripperState.OPEN
    state.joints.joint_4 = -0.7
    state.joints.joint_5 = 0.7
    return "Simulated arm woke up in ready pose with gripper open (Task 0)."


def _pick_object(state: SimulatorState) -> str:
    state.x = 0.5
    state.y = 0.5
    state.z = -0.25
    state.joints.joint_1 = -1.14
    state.joints.joint_2 = -0.6
    state.joints.joint_3 = -0.07
    state.gripper_state = GripperState.CLOSED
    state.joints.joint_4 = 0.0
    state.joints.joint_5 = 0.0
    return "Simulated arm moved to pick pose and closed gripper (Task 1)."


def _place_object(state: SimulatorState) -> str:
    state.x = -0.5
    state.y = 0.4
    state.z = -0.1
    state.joints.joint_1 = 0.7
    state.joints.joint_2 = -0.45
    state.joints.joint_3 = -0.25
    state.gripper_state = GripperState.OPEN
    state.joints.joint_4 = -0.7
    state.joints.joint_5 = 0.7
    return "Simulated arm moved to place pose and opened gripper (Task 3)."


def _sleep_pose(state: SimulatorState) -> str:
    state.x = 1.0
    state.y = 0.0
    state.z = -0.75
    state.joints.joint_1 = -1.57
    state.joints.joint_2 = 0.0
    state.joints.joint_3 = -0.9
    state.gripper_state = GripperState.CLOSED
    state.joints.joint_4 = 0.0
    state.joints.joint_5 = 0.0
    return "Simulated arm parked in sleep pose (Task 2)."


class LightweightRobotSimulator:
    """Thread/async-safe simulated robot endpoint with live WebSocket broadcast support."""

    def __init__(self, default_delay_seconds: float = 0.05) -> None:
        self._default_delay_seconds = default_delay_seconds
        self._state = SimulatorState(
            faults=SimulatorFaultConfig(simulated_delay_seconds=default_delay_seconds)
        )
        self._lock = asyncio.Lock()
        self._stop_event = asyncio.Event()
        self._results: dict[str, CommandRecord] = {}
        self._subscribers: set[asyncio.Queue[dict]] = set()

    def subscribe(self) -> asyncio.Queue[dict]:
        """Register a listener queue for real-time simulator status broadcasts."""
        queue: asyncio.Queue[dict] = asyncio.Queue(maxsize=32)
        self._subscribers.add(queue)
        return queue

    def unsubscribe(self, queue: asyncio.Queue[dict]) -> None:
        """Remove a registered listener queue."""
        self._subscribers.discard(queue)

    async def _publish_status(self) -> None:
        if not self._subscribers:
            return
        snapshot = (await self.get_status()).model_dump(mode="json")
        payload = {"type": "state_snapshot", "data": snapshot}
        for queue in list(self._subscribers):
            if queue.full():
                try:
                    queue.get_nowait()
                except asyncio.QueueEmpty:
                    pass
            try:
                queue.put_nowait(payload)
            except asyncio.QueueFull:
                pass

    def _build_joint_states(self, state: SimulatorState) -> list[JointStateInfo]:
        return [
            JointStateInfo(
                name="joint_1",
                position_rad=state.joints.joint_1,
                min_rad=round(-HALF_PI, 4),
                max_rad=round(HALF_PI, 4),
                axis="Z",
            ),
            JointStateInfo(
                name="joint_2",
                position_rad=state.joints.joint_2,
                min_rad=round(-HALF_PI, 4),
                max_rad=round(HALF_PI, 4),
                axis="X",
            ),
            JointStateInfo(
                name="joint_3",
                position_rad=state.joints.joint_3,
                min_rad=round(-HALF_PI, 4),
                max_rad=round(HALF_PI, 4),
                axis="X",
            ),
            JointStateInfo(
                name="joint_4",
                position_rad=state.joints.joint_4,
                min_rad=round(-HALF_PI, 4),
                max_rad=0.0,
                axis="Z",
            ),
            JointStateInfo(
                name="joint_5",
                position_rad=state.joints.joint_5,
                min_rad=0.0,
                max_rad=round(HALF_PI, 4),
                axis="Z",
                mimic_of="joint_4",
            ),
        ]

    async def get_status(self) -> RobotStatusResponse:
        async with self._lock:
            connected = self._state.faults.connected
            motion_state = (
                self._state.motion_state
                if connected
                else RobotMotionState.DISCONNECTED
            )
            warnings = [
                "SIMULATION MODE ACTIVE: Responses do not reflect physical robot hardware."
            ]
            if self._state.emergency_stopped:
                warnings.append(
                    "Simulated E-Stop is active (software only; hardware E-Stop not verified)."
                )
            if not connected:
                warnings.append("Simulated connection loss is active (ROBOT_DISCONNECTED).")

            return RobotStatusResponse(
                execution_mode=ExecutionMode.SIMULATION,
                is_simulated=True,
                hardware_connected=False,
                adapter_name="lightweight_python_simulator",
                connected=connected,
                motion_state=motion_state,
                gripper_state=self._state.gripper_state,
                emergency_stopped=self._state.emergency_stopped,
                physical_estop_verified=False,
                active_command_id=self._state.active_command_id,
                last_command=self._state.last_command,
                simulated_pose=SimulatedWorkspacePose(
                    x=self._state.x,
                    y=self._state.y,
                    z=self._state.z,
                ),
                joint_states=self._build_joint_states(self._state),
                model_notice=(
                    "URDF kinematics verified from Ahmednadi812/arm_ws (5-DOF joint_1..joint_5); "
                    "visual link meshes are lightweight provisional placeholders."
                ),
                warnings=warnings,
            )

    async def execute_command(
        self, command_id: str, validated: ValidatedCommand
    ) -> CommandRecord:
        """Simulate execution of an already allowlist-validated command."""
        if validated.command == ProvisionalCommandName.STOP:
            stop_result = await self.emergency_stop(
                reason="STOP command received via command endpoint",
                request_id=validated.request_id,
                command_id=command_id,
            )
            record = CommandRecord(
                command_id=command_id,
                request_id=validated.request_id,
                command=validated.command.value,
                parameters={},
                language=validated.language,
                source=validated.source,
                status=CommandStatus.STOPPED,
                execution_mode=ExecutionMode.SIMULATION,
                is_simulated=True,
                hardware_connected=False,
                message=stop_result.message,
                completed_at=utc_now(),
            )
            async with self._lock:
                self._results[command_id] = record
            await self._publish_status()
            return record

        async with self._lock:
            if not self._state.faults.connected:
                raise RobotDisconnectedError(
                    "Simulated robot is disconnected (ROBOT_DISCONNECTED)."
                )
            if self._state.emergency_stopped:
                raise EmergencyStopActiveError()
            if self._state.active_command_id is not None:
                raise RobotAdapterError(
                    error_code="ROBOT_BUSY",
                    message="Simulated robot is currently executing another command.",
                    status_code=409,
                    details={"active_command_id": self._state.active_command_id},
                )

            delay = self._state.faults.simulated_delay_seconds
            should_fail = (
                self._state.faults.always_fail or self._state.faults.fail_next_command
            )
            if self._state.faults.fail_next_command:
                self._state.faults.fail_next_command = False

            self._stop_event.clear()
            self._state.active_command_id = command_id
            self._state.motion_state = RobotMotionState.EXECUTING

        await self._publish_status()

        try:
            interrupted = await self._wait_for_delay_or_stop(delay)
        except asyncio.CancelledError:
            async with self._lock:
                if self._state.active_command_id == command_id:
                    self._state.active_command_id = None
                    self._state.motion_state = RobotMotionState.ERROR
            await self._publish_status()
            raise

        async with self._lock:
            self._state.active_command_id = None

            if interrupted or self._state.emergency_stopped:
                self._state.motion_state = RobotMotionState.STOPPED
                self._state.last_command = validated.command.value
                record = CommandRecord(
                    command_id=command_id,
                    request_id=validated.request_id,
                    command=validated.command.value,
                    parameters={},
                    language=validated.language,
                    source=validated.source,
                    status=CommandStatus.STOPPED,
                    execution_mode=ExecutionMode.SIMULATION,
                    is_simulated=True,
                    hardware_connected=False,
                    message="Simulated command interrupted by emergency stop.",
                    error_code="INTERRUPTED_BY_STOP",
                    completed_at=utc_now(),
                )
                self._results[command_id] = record
                completed_record = record
                raise_disconnect = False
            elif not self._state.faults.connected:
                self._state.motion_state = RobotMotionState.DISCONNECTED
                completed_record = None
                raise_disconnect = True
            elif should_fail:
                self._state.motion_state = RobotMotionState.ERROR
                self._state.last_command = validated.command.value
                record = CommandRecord(
                    command_id=command_id,
                    request_id=validated.request_id,
                    command=validated.command.value,
                    parameters={},
                    language=validated.language,
                    source=validated.source,
                    status=CommandStatus.FAILED,
                    execution_mode=ExecutionMode.SIMULATION,
                    is_simulated=True,
                    hardware_connected=False,
                    message=f"Simulated execution failure for {validated.command.value}.",
                    error_code="SIMULATED_EXECUTION_FAILURE",
                    completed_at=utc_now(),
                )
                self._results[command_id] = record
                completed_record = record
                raise_disconnect = False
            else:
                completion_message = _apply_motion(self._state, validated.command)
                self._state.motion_state = RobotMotionState.IDLE
                self._state.last_command = validated.command.value
                record = CommandRecord(
                    command_id=command_id,
                    request_id=validated.request_id,
                    command=validated.command.value,
                    parameters={},
                    language=validated.language,
                    source=validated.source,
                    status=CommandStatus.COMPLETED,
                    execution_mode=ExecutionMode.SIMULATION,
                    is_simulated=True,
                    hardware_connected=False,
                    message=completion_message,
                    completed_at=utc_now(),
                )
                self._results[command_id] = record
                completed_record = record
                raise_disconnect = False

        await self._publish_status()
        if raise_disconnect:
            raise RobotDisconnectedError(
                "Simulated connection dropped during command execution."
            )
        assert completed_record is not None
        return completed_record

    async def _wait_for_delay_or_stop(self, delay: float) -> bool:
        """Sleep for simulated execution delay while allowing immediate stop preemption."""
        if delay <= 0:
            return self._stop_event.is_set()
        try:
            await asyncio.wait_for(self._stop_event.wait(), timeout=delay)
            return True
        except asyncio.TimeoutError:
            return False

    async def emergency_stop(
        self,
        reason: str,
        request_id: str,
        command_id: str | None = None,
    ) -> StopResponse:
        """Immediately latch software E-Stop and interrupt any active simulated command."""
        self._stop_event.set()
        async with self._lock:
            if not self._state.faults.connected:
                raise RobotDisconnectedError(
                    "Cannot confirm stop: simulated robot is disconnected (ROBOT_DISCONNECTED)."
                )
            interrupted_id = self._state.active_command_id
            self._state.emergency_stopped = True
            self._state.motion_state = RobotMotionState.STOPPED
            self._state.last_command = ProvisionalCommandName.STOP.value
            self._state.active_command_id = None

            if interrupted_id and interrupted_id in self._results:
                self._results[interrupted_id].status = CommandStatus.STOPPED

            response = StopResponse(
                status=CommandStatus.STOPPED,
                execution_mode=ExecutionMode.SIMULATION,
                is_simulated=True,
                hardware_connected=False,
                emergency_stopped=True,
                physical_estop_verified=False,
                interrupted_command_id=interrupted_id or command_id,
                message=(
                    f"Simulated emergency stop engaged ({reason}). "
                    "NOTE: Simulation only; physical hardware E-Stop is not present."
                ),
                request_id=request_id,
            )

        await self._publish_status()
        return response

    async def get_command_result(self, command_id: str) -> CommandRecord | None:
        async with self._lock:
            return self._results.get(command_id)

    async def clear_estop(self) -> RobotStatusResponse:
        """Release a latched software E-Stop without resetting joints or history."""
        self._stop_event.clear()
        async with self._lock:
            self._state.emergency_stopped = False
            if self._state.motion_state == RobotMotionState.STOPPED:
                self._state.motion_state = (
                    RobotMotionState.IDLE
                    if self._state.faults.connected
                    else RobotMotionState.DISCONNECTED
                )
        await self._publish_status()
        return await self.get_status()

    async def update_faults(self, update: SimulatorFaultUpdateRequest) -> RobotStatusResponse:
        async with self._lock:
            if update.connected is not None:
                self._state.faults.connected = update.connected
                if update.connected and self._state.motion_state == RobotMotionState.DISCONNECTED:
                    self._state.motion_state = (
                        RobotMotionState.STOPPED
                        if self._state.emergency_stopped
                        else RobotMotionState.IDLE
                    )
            if update.simulated_delay_seconds is not None:
                self._state.faults.simulated_delay_seconds = update.simulated_delay_seconds
            if update.fail_next_command is not None:
                self._state.faults.fail_next_command = update.fail_next_command
            if update.always_fail is not None:
                self._state.faults.always_fail = update.always_fail
        await self._publish_status()
        return await self.get_status()

    async def reset(self) -> RobotStatusResponse:
        self._stop_event.clear()
        async with self._lock:
            self._state = SimulatorState(
                faults=SimulatorFaultConfig(
                    simulated_delay_seconds=self._default_delay_seconds
                )
            )
            self._results.clear()
        await self._publish_status()
        return await self.get_status()
