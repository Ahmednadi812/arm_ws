cmake_minimum_required(VERSION 3.8)
project(arm_remote)

if(CMAKE_COMPILER_IS_GNUCXX OR CMAKE_CXX_COMPILER_ID MATCHES "Clang")
  add_compile_options(-Wall -Wextra -Wpedantic)
endif()

find_package(ament_cmake REQUIRED)
find_package(ament_cmake_python REQUIRED)
find_package(rclcpp REQUIRED)
find_package(rclcpp_action REQUIRED)
find_package(rclcpp_components REQUIRED)
find_package(moveit_ros_planning_interface REQUIRED)
find_package(arm_msgs REQUIRED)
find_package(tf2 REQUIRED)

add_library(task_server SHARED src/task_server.cpp)
target_compile_definitions(task_server PRIVATE "COMPOSITION_BUILDING_DLL")
ament_target_dependencies(task_server
  rclcpp
  rclcpp_action
  rclcpp_components
  moveit_ros_planning_interface
  arm_msgs
)

rclcpp_components_register_node(task_server
  PLUGIN "arm_remote::TaskServer"
  EXECUTABLE task_server_node
)

add_executable(angles_converter src/angles_converter.cpp)
ament_target_dependencies(angles_converter
  rclcpp
  arm_msgs
  tf2
)

ament_python_install_package(${PROJECT_NAME})

install(
  TARGETS task_server
  ARCHIVE DESTINATION lib
  LIBRARY DESTINATION lib
  RUNTIME DESTINATION bin
)

install(
  TARGETS angles_converter
  DESTINATION lib/${PROJECT_NAME}
)

install(
  PROGRAMS
    ${PROJECT_NAME}/alexa_interface.py
    ${PROJECT_NAME}/ros2_voice_bridge.py
  DESTINATION lib/${PROJECT_NAME}
)

install(
  DIRECTORY launch
  DESTINATION share/${PROJECT_NAME}
)

if(BUILD_TESTING)
  find_package(ament_lint_auto REQUIRED)
  set(ament_cmake_copyright_FOUND TRUE)
  set(ament_cmake_cpplint_FOUND TRUE)
  ament_lint_auto_find_test_dependencies()
endif()

ament_package()
