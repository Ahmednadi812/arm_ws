import os
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.conditions import IfCondition
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node
from moveit_configs_utils import MoveItConfigsBuilder
from ament_index_python.packages import get_package_share_directory


def generate_launch_description():

    is_sim_arg = DeclareLaunchArgument(
        "is_sim",
        default_value="True",
    )
    use_alexa_arg = DeclareLaunchArgument(
        "use_alexa",
        default_value="True",
        description="Whether to launch the Flask / Alexa remote task interface",
    )
    use_voice_bridge_arg = DeclareLaunchArgument(
        "use_voice_bridge",
        default_value="True",
        description="Whether to launch the HTTP bridge for voice_robot_arm (port 8100)",
    )

    is_sim = LaunchConfiguration("is_sim")
    use_alexa = LaunchConfiguration("use_alexa")
    use_voice_bridge = LaunchConfiguration("use_voice_bridge")

    moveit_config = (
        MoveItConfigsBuilder("arm", package_name="arm_moveit")
        .robot_description(
            file_path=os.path.join(
                get_package_share_directory("arm_description"),
                "urdf",
                "arm.urdf.xacro",
            )
        )
        .robot_description_semantic(file_path="config/arm.srdf")
        .trajectory_execution(file_path="config/moveit_controllers.yaml")
        .to_moveit_configs()
    )

    task_server_node = Node(
        package="arm_remote",
        executable="task_server_node",
        output="screen",
        parameters=[
            moveit_config.to_dict(),
            {"use_sim_time": is_sim},
        ],
    )

    angles_converter_node = Node(
        package="arm_remote",
        executable="angles_converter",
        output="screen",
        parameters=[{"use_sim_time": is_sim}],
    )

    alexa_interface_node = Node(
        package="arm_remote",
        executable="alexa_interface.py",
        output="screen",
        condition=IfCondition(use_alexa),
        parameters=[{"use_sim_time": is_sim}],
    )

    voice_bridge_node = Node(
        package="arm_remote",
        executable="ros2_voice_bridge.py",
        output="screen",
        condition=IfCondition(use_voice_bridge),
        parameters=[{"use_sim_time": is_sim}],
    )

    return LaunchDescription(
        [
            is_sim_arg,
            use_alexa_arg,
            use_voice_bridge_arg,
            task_server_node,
            angles_converter_node,
            alexa_interface_node,
            voice_bridge_node,
        ]
    )
