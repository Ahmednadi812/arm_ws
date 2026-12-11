import os
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, IncludeLaunchDescription
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch.substitutions import LaunchConfiguration
from ament_index_python.packages import get_package_share_directory


def generate_launch_description():

    headless_arg = DeclareLaunchArgument(
        "headless",
        default_value="False",
        description="Run Gazebo simulation headless (-s) without GUI",
    )
    use_rviz_arg = DeclareLaunchArgument(
        "use_rviz",
        default_value="True",
        description="Whether to launch RViz2 with MoveIt",
    )
    use_alexa_arg = DeclareLaunchArgument(
        "use_alexa",
        default_value="True",
        description="Whether to launch the Flask / Alexa remote interface",
    )
    use_voice_bridge_arg = DeclareLaunchArgument(
        "use_voice_bridge",
        default_value="True",
        description="Whether to launch the HTTP bridge for voice_robot_arm (port 8100)",
    )

    headless = LaunchConfiguration("headless")
    use_rviz = LaunchConfiguration("use_rviz")
    use_alexa = LaunchConfiguration("use_alexa")
    use_voice_bridge = LaunchConfiguration("use_voice_bridge")

    gazebo = IncludeLaunchDescription(
        PythonLaunchDescriptionSource(
            os.path.join(
                get_package_share_directory("arm_description"),
                "launch",
                "gazebo.launch.py",
            )
        ),
        launch_arguments={"headless": headless}.items(),
    )

    controller = IncludeLaunchDescription(
        PythonLaunchDescriptionSource(
            os.path.join(
                get_package_share_directory("arm_controller"),
                "launch",
                "controller.launch.py",
            )
        ),
        launch_arguments={"is_sim": "True"}.items(),
    )

    moveit = IncludeLaunchDescription(
        PythonLaunchDescriptionSource(
            os.path.join(
                get_package_share_directory("arm_moveit"),
                "launch",
                "moveit.launch.py",
            )
        ),
        launch_arguments={"is_sim": "True", "use_rviz": use_rviz}.items(),
    )

    remote_interface = IncludeLaunchDescription(
        PythonLaunchDescriptionSource(
            os.path.join(
                get_package_share_directory("arm_remote"),
                "launch",
                "remote_interface.launch.py",
            )
        ),
        launch_arguments={
            "is_sim": "True",
            "use_alexa": use_alexa,
            "use_voice_bridge": use_voice_bridge,
        }.items(),
    )

    return LaunchDescription(
        [
            headless_arg,
            use_rviz_arg,
            use_alexa_arg,
            use_voice_bridge_arg,
            gazebo,
            controller,
            moveit,
            remote_interface,
        ]
    )
