
import os
from pathlib import Path

from ament_index_python.packages import get_package_share_directory

from launch import LaunchDescription
from launch.actions import (
    DeclareLaunchArgument,
    SetEnvironmentVariable,
    IncludeLaunchDescription,
)
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch.substitutions import Command, LaunchConfiguration

from launch_ros.actions import Node
from launch_ros.parameter_descriptions import ParameterValue


def generate_launch_description():

    # Get the package directory
    arm_description_dir = get_package_share_directory(
        "arm_description"
    )

    # Declare the robot model argument
    model_arg = DeclareLaunchArgument(
        name="model",
        default_value=os.path.join(
            arm_description_dir,
            "urdf",
            "arm.urdf.xacro",
        ),
        description="Absolute path to the robot URDF/Xacro file",
    )

    # Configure Gazebo resource path for meshes and models
    gazebo_resource_path = SetEnvironmentVariable(
        name="GZ_SIM_RESOURCE_PATH",
        value=[
            str(Path(arm_description_dir).parent.resolve())
        ],
    )

    # Configure Gazebo compatibility for ROS 2 Humble
    ros_distro = os.environ.get("ROS_DISTRO", "humble")

    is_ignition = "True" if ros_distro == "humble" else "False"

    physics_engine = (
        ""
        if ros_distro == "humble"
        else "--physics-engine gz-physics-bullet-featherstone-plugin"
    )

    # Process the Xacro file
    robot_description = ParameterValue(
        Command(
            [
                "xacro ",
                LaunchConfiguration("model"),
                " is_ignition:=",
                is_ignition,
            ]
        ),
        value_type=str,
    )

    # Publish the robot description and TF transforms
    robot_state_publisher_node = Node(
        package="robot_state_publisher",
        executable="robot_state_publisher",
        parameters=[
            {
                "robot_description": robot_description,
                "use_sim_time": True,
            }
        ],
    )

    # Launch Gazebo Sim
    gazebo = IncludeLaunchDescription(
        PythonLaunchDescriptionSource(
            os.path.join(
                get_package_share_directory("ros_gz_sim"),
                "launch",
                "gz_sim.launch.py",
            )
        ),
        launch_arguments=[
            (
                "gz_args",
                [" -v 4 -r empty.sdf ", physics_engine],
            )
        ],
    )

    # Spawn the robot in Gazebo
    gz_spawn_entity = Node(
        package="ros_gz_sim",
        executable="create",
        output="screen",
        arguments=[
            "-topic",
            "robot_description",
            "-name",
            "arm",
        ],
    )

    # Bridge the simulation clock to ROS 2
    gz_ros2_bridge = Node(
        package="ros_gz_bridge",
        executable="parameter_bridge",
        arguments=[
            # Simulation clock
            "/clock@rosgraph_msgs/msg/Clock[gz.msgs.Clock",
            # RGB camera image
            "/image_raw@sensor_msgs/msg/Image[gz.msgs.Image",

            # Camera calibration information
            "/camera_info@sensor_msgs/msg/CameraInfo[gz.msgs.CameraInfo",
        ],
        output="screen",
    )

    return LaunchDescription(
        [
            model_arg,
            gazebo_resource_path,
            robot_state_publisher_node,
            gazebo,
            gz_ros2_bridge,
            gz_spawn_entity,
        ]
    )
