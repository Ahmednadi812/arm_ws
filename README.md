<p align="center">
  <img src="https://img.shields.io/badge/ROS%202-Humble%20|%20Iron-blue?logo=ros&logoColor=white" alt="ROS 2"/>
  <img src="https://img.shields.io/badge/Gazebo-Ignition%20|%20Sim-orange?logo=gazebo&logoColor=white" alt="Gazebo"/>
  <img src="https://img.shields.io/badge/MoveIt%202-Motion%20Planning-green?logo=data:image/svg+xml;base64,..." alt="MoveIt 2"/>
  <img src="https://img.shields.io/badge/License-MIT-yellow" alt="License"/>
</p>

# 🤖 Robotic Arm Workspace (`arm_ws`)

A complete **ROS 2** workspace for simulating and controlling a **5-DOF robotic manipulator** with a parallel gripper. The project covers the full robotics pipeline — from URDF modeling and Gazebo simulation to ros2_control integration and MoveIt 2 motion planning — and is designed to work with both simulated and real hardware.

---

## 📑 Table of Contents

- [Features](#-features)
- [Architecture](#-architecture)
- [Packages](#-packages)
- [Prerequisites](#-prerequisites)
- [Installation](#-installation)
- [Usage](#-usage)
  - [Visualize in RViz](#1-visualize-in-rviz)
  - [Simulate in Gazebo](#2-simulate-in-gazebo)
  - [Launch Controllers](#3-launch-ros2_control-controllers)
  - [Motion Planning with MoveIt 2](#4-motion-planning-with-moveit-2)
  - [Slider Joint Control](#5-slider-joint-control-gui)
- [Project Structure](#-project-structure)
- [Robot Specification](#-robot-specification)
- [Contributing](#-contributing)
- [License](#-license)

---

## ✨ Features

| Category | Details |
|---|---|
| **URDF / Xacro** | Parameterized robot model with STL meshes, collision geometry, and inertial properties |
| **Gazebo Simulation** | Full physics simulation with Ignition (Humble) and Gazebo Sim (Iron+) support |
| **ros2_control** | `JointTrajectoryController` for the arm and gripper with position command interfaces |
| **MoveIt 2** | Complete motion planning with KDL kinematics, Pilz industrial planner support, and SRDF configuration |
| **RGB Camera** | Simulated Pi camera with image bridging to ROS 2 topics |
| **Dual Hardware** | Seamless switching between simulation (`ign_ros2_control`) and real hardware (`armInterface` via serial) |
| **Slider GUI** | Interactive joint control node for real-time joint position publishing |

---

## 🏗 Architecture

```
                    ┌─────────────────────────────────────┐
                    │           MoveIt 2                   │
                    │   (Motion Planning + RViz Plugin)    │
                    └──────────────┬──────────────────────┘
                                   │ FollowJointTrajectory
                    ┌──────────────▼──────────────────────┐
                    │       ros2_control                    │
                    │  ┌─────────────┐ ┌────────────────┐  │
                    │  │arm_controller│ │gripper_controller│ │
                    │  │ (joints 1-3) │ │   (joint 4-5)   │ │
                    │  └──────┬──────┘ └───────┬────────┘  │
                    └─────────┼────────────────┼───────────┘
                              │                │
              ┌───────────────▼────────────────▼──────────────┐
              │              Hardware Interface                │
              │  ┌──────────────────┐  ┌───────────────────┐   │
              │  │  IgnitionSystem   │  │   armInterface    │   │
              │  │  (Simulation)     │  │ (Real /dev/ttyACM0│)  │
              │  └──────────────────┘  └───────────────────┘   │
              └────────────────────────────────────────────────┘
```

---

## 📦 Packages

### `arm_description`
> Robot model, meshes, and visualization launch files.

- **URDF/Xacro** — Parameterized robot description with `is_sim` and `is_ignition` arguments
- **STL Meshes** — 14 detailed mesh files for all links (basement, arms, gripper fingers, camera, etc.)
- **Launch Files:**
  - `display.launch.py` — RViz visualization with `joint_state_publisher_gui`
  - `gazebo.launch.py` — Full Gazebo simulation with robot spawning, clock bridge, and camera bridge

### `arm_controller`
> ros2_control configuration and joint control nodes.

- **Controller Config** (`arm_controllers.yaml`) — Defines `arm_controller` (joints 1–3), `gripper_controller` (joint 4), and `joint_state_broadcaster`
- **Launch Files:**
  - `controller.launch.py` — Spawns `ros2_control_node` with all controllers
  - `slider_controller.launch.py` — Launches the slider GUI control node
- **Slider Control Node** (`slider_control.py`) — Subscribes to `joint_commands` and publishes trajectories to arm/gripper controllers

### `arm_moveit`
> MoveIt 2 motion planning configuration.

- **SRDF** (`arm.srdf`) — Defines `arm` group (joints 1–3) and `gripper` group (joints 4–5) with collision matrix
- **Kinematics** — KDL solver with position-only IK
- **Planning** — Pilz cartesian limits, joint velocity/acceleration limits
- **Launch File** (`moveit.launch.py`) — Starts `move_group` node and RViz with MoveIt plugin

---

## 📋 Prerequisites

- **Ubuntu 22.04** (Humble) or **Ubuntu 24.04** (Iron/Jazzy)
- **ROS 2 Humble / Iron / Jazzy**
- **Gazebo** (Ignition Fortress for Humble, or Gazebo Sim for Iron+)

### Required ROS 2 Packages

```bash
sudo apt update && sudo apt install -y \
  ros-${ROS_DISTRO}-xacro \
  ros-${ROS_DISTRO}-robot-state-publisher \
  ros-${ROS_DISTRO}-joint-state-publisher-gui \
  ros-${ROS_DISTRO}-rviz2 \
  ros-${ROS_DISTRO}-ros-gz-sim \
  ros-${ROS_DISTRO}-ros-gz-bridge \
  ros-${ROS_DISTRO}-controller-manager \
  ros-${ROS_DISTRO}-joint-trajectory-controller \
  ros-${ROS_DISTRO}-joint-state-broadcaster \
  ros-${ROS_DISTRO}-moveit \
  ros-${ROS_DISTRO}-moveit-configs-utils
```

For **ROS 2 Humble**:
```bash
sudo apt install -y ros-humble-ign-ros2-control
```

For **ROS 2 Iron+**:
```bash
sudo apt install -y ros-${ROS_DISTRO}-gz-ros2-control
```

---

## 🚀 Installation

```bash
# Clone the repository
cd ~
git clone https://github.com/Ahmednadi812/arm_ws.git
cd arm_ws

# Install dependencies
rosdep install --from-paths src --ignore-src -r -y

# Build the workspace
colcon build --symlink-install

# Source the workspace
source install/setup.bash
```

> **Tip:** Add `source ~/arm_ws/install/setup.bash` to your `~/.bashrc` for automatic sourcing.

---

## 🎮 Usage

### 1. Visualize in RViz

View the robot model and interactively move joints with the GUI sliders:

```bash
ros2 launch arm_description display.launch.py
```

### 2. Simulate in Gazebo

Launch the robot in Gazebo with physics simulation:

```bash
ros2 launch arm_description gazebo.launch.py
```

### 3. Launch ros2_control Controllers

After launching Gazebo, spawn the controllers in a **new terminal**:

```bash
ros2 launch arm_controller controller.launch.py
```

### 4. Motion Planning with MoveIt 2

Launch MoveIt 2 with the move_group node and RViz motion planning plugin:

```bash
ros2 launch arm_moveit moveit.launch.py
```

> Set `is_sim:=False` to use with real hardware:
> ```bash
> ros2 launch arm_moveit moveit.launch.py is_sim:=False
> ```

### 5. Slider Joint Control (GUI)

For manual joint-level control via slider interface:

```bash
ros2 launch arm_controller slider_controller.launch.py
```

---

## 📂 Project Structure

```
arm_ws/
├── README.md
├── .gitignore
└── src/
    ├── arm_description/          # Robot model & simulation
    │   ├── urdf/
    │   │   ├── arm.urdf.xacro            # Main robot description
    │   │   ├── arm_ros2_control.xacro     # ros2_control hardware interfaces
    │   │   └── arm_gazebo.xacro           # Gazebo plugin configuration
    │   ├── meshes/                        # STL mesh files (14 parts)
    │   ├── launch/
    │   │   ├── display.launch.py          # RViz visualization
    │   │   └── gazebo.launch.py           # Gazebo simulation
    │   ├── rviz/                          # RViz config files
    │   ├── CMakeLists.txt
    │   └── package.xml
    │
    ├── arm_controller/           # Joint controllers & control nodes
    │   ├── config/
    │   │   └── arm_controllers.yaml       # Controller manager config
    │   ├── arm_controller/
    │   │   └── slider_control.py          # Slider GUI control node
    │   ├── launch/
    │   │   ├── controller.launch.py       # Controller spawner
    │   │   └── slider_controller.launch.py
    │   ├── CMakeLists.txt
    │   └── package.xml
    │
    └── arm_moveit/               # MoveIt 2 motion planning
        ├── config/
        │   ├── arm.srdf                   # Semantic robot description
        │   ├── kinematics.yaml            # KDL solver config
        │   ├── moveit_controllers.yaml    # MoveIt controller mapping
        │   ├── joint_limits.yaml          # Velocity & acceleration limits
        │   ├── initial_positions.yaml     # Home position
        │   └── pilz_cartesian_limits.yaml # Pilz planner limits
        ├── launch/
        │   └── moveit.launch.py           # MoveIt launch file
        ├── CMakeLists.txt
        └── package.xml
```

---

## 🔧 Robot Specification

| Property | Value |
|---|---|
| **Degrees of Freedom** | 5 (3 arm joints + 2 mimic gripper joints) |
| **Actuated Joints** | 4 (`joint_1`–`joint_4`; `joint_5` mimics `joint_4`) |
| **Joint Type** | Revolute (all joints) |
| **Joint Range** | ±90° (±π/2 rad) per joint |
| **Max Effort** | 30.0 N·m |
| **Max Velocity** | 10.0 rad/s |
| **End Effector** | Parallel gripper (left + right fingers) |
| **Sensor** | RGB camera (Pi Camera) mounted on base |
| **Hardware Interface** | Position command / Position state |
| **Kinematics Solver** | KDL (position-only IK) |

### Kinematic Chain

```
world ─── base_link ─── base_plate ─── forward_drive_arm ─── horizontal_arm ─── claw_support ─┬─ gripper_right
         (fixed)      (joint_1: Z)    (joint_2: X)          (joint_3: X)       (fixed)        └─ gripper_left
                                                                                                 (mimic joint_4)
         └── rgb_camera (fixed)
```

---

## 🤝 Contributing

Contributions are welcome! Feel free to open issues or submit pull requests.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

---

## 📄 License

This project is open source. See the [LICENSE](LICENSE) file for details.

---

<p align="center">
  Made with ❤️ using ROS 2, Gazebo, and MoveIt 2
</p>
