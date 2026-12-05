"""Internal state models for the lightweight Python robot simulator."""

from dataclasses import dataclass, field
import math

from app.models.commands import GripperState, RobotMotionState


HALF_PI = math.pi / 2.0
OPEN_GRIPPER_RAD = -1.05
CLOSED_GRIPPER_RAD = 0.0


@dataclass
class SimulatorFaultConfig:
    """Configurable fault/delay parameters for simulation testing."""

    connected: bool = True
    simulated_delay_seconds: float = 0.05
    fail_next_command: bool = False
    always_fail: bool = False


@dataclass
class SimulatorJointPositions:
    """5-DOF simulated joint angles bounded to Ahmednadi812/arm_ws URDF limits."""

    joint_1: float = 0.0
    joint_2: float = 0.0
    joint_3: float = 0.0
    joint_4: float = OPEN_GRIPPER_RAD
    joint_5: float = -OPEN_GRIPPER_RAD


@dataclass
class SimulatorState:
    """In-memory conceptual and kinematic state of the simulated robotic arm."""

    motion_state: RobotMotionState = RobotMotionState.IDLE
    gripper_state: GripperState = GripperState.OPEN
    emergency_stopped: bool = False
    active_command_id: str | None = None
    last_command: str | None = None
    x: float = 0.0
    y: float = 0.0
    z: float = 0.0
    joints: SimulatorJointPositions = field(default_factory=SimulatorJointPositions)
    faults: SimulatorFaultConfig = field(default_factory=SimulatorFaultConfig)
