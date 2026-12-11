#include "arm_controller/arm_interface.hpp"

#include <algorithm>
#include <cmath>

#include <hardware_interface/types/hardware_interface_type_values.hpp>
#include <pluginlib/class_list_macros.hpp>

namespace arm_controller
{

namespace
{
std::string compensateZeros(int value)
{
  if (value < 10) {
    return "00";
  }
  if (value < 100) {
    return "0";
  }
  return "";
}
}  // namespace

ArmInterface::~ArmInterface()
{
  if (arduino_.IsOpen()) {
    try {
      arduino_.Close();
    } catch (...) {
      RCLCPP_FATAL_STREAM(
        rclcpp::get_logger("ArmInterface"),
        "Something went wrong while closing connection with port " << port_);
    }
  }
}

CallbackReturn ArmInterface::on_init(const hardware_interface::HardwareInfo & hardware_info)
{
  CallbackReturn result = hardware_interface::SystemInterface::on_init(hardware_info);
  if (result != CallbackReturn::SUCCESS) {
    return result;
  }

  port_ = info_.hardware_parameters.count("port")
    ? info_.hardware_parameters.at("port")
    : "/dev/ttyACM0";

  if (info_.joints.size() < 4) {
    RCLCPP_FATAL(
      rclcpp::get_logger("ArmInterface"),
      "Expected at least 4 joints in hardware info, got %zu",
      info_.joints.size());
    return CallbackReturn::ERROR;
  }

  position_commands_.assign(info_.joints.size(), 0.0);
  prev_position_commands_.assign(info_.joints.size(), 0.0);
  position_states_.assign(info_.joints.size(), 0.0);

  return CallbackReturn::SUCCESS;
}

std::vector<hardware_interface::StateInterface> ArmInterface::export_state_interfaces()
{
  std::vector<hardware_interface::StateInterface> state_interfaces;
  state_interfaces.reserve(info_.joints.size());
  for (size_t i = 0; i < info_.joints.size(); ++i) {
    state_interfaces.emplace_back(
      info_.joints[i].name, hardware_interface::HW_IF_POSITION, &position_states_[i]);
  }
  return state_interfaces;
}

std::vector<hardware_interface::CommandInterface> ArmInterface::export_command_interfaces()
{
  std::vector<hardware_interface::CommandInterface> command_interfaces;
  command_interfaces.reserve(info_.joints.size());
  for (size_t i = 0; i < info_.joints.size(); ++i) {
    command_interfaces.emplace_back(
      info_.joints[i].name, hardware_interface::HW_IF_POSITION, &position_commands_[i]);
  }
  return command_interfaces;
}

CallbackReturn ArmInterface::on_activate(const rclcpp_lifecycle::State & /*previous_state*/)
{
  RCLCPP_INFO(rclcpp::get_logger("ArmInterface"), "Starting robot hardware...");

  std::fill(position_commands_.begin(), position_commands_.end(), 0.0);
  std::fill(prev_position_commands_.begin(), prev_position_commands_.end(), 0.0);
  std::fill(position_states_.begin(), position_states_.end(), 0.0);
  prev_sent_angles_ = {-1, -1, -1, -1};

  try {
    arduino_.Open(port_);
    arduino_.SetBaudRate(LibSerial::BaudRate::BAUD_115200);
  } catch (...) {
    RCLCPP_FATAL_STREAM(
      rclcpp::get_logger("ArmInterface"),
      "Something went wrong while interacting with port " << port_);
    return CallbackReturn::FAILURE;
  }

  RCLCPP_INFO(
    rclcpp::get_logger("ArmInterface"),
    "Hardware started on port %s, ready to take commands", port_.c_str());
  return CallbackReturn::SUCCESS;
}

CallbackReturn ArmInterface::on_deactivate(const rclcpp_lifecycle::State & /*previous_state*/)
{
  RCLCPP_INFO(rclcpp::get_logger("ArmInterface"), "Stopping robot hardware...");

  if (arduino_.IsOpen()) {
    try {
      arduino_.Close();
    } catch (...) {
      RCLCPP_FATAL_STREAM(
        rclcpp::get_logger("ArmInterface"),
        "Something went wrong while closing connection with port " << port_);
      return CallbackReturn::FAILURE;
    }
  }

  RCLCPP_INFO(rclcpp::get_logger("ArmInterface"), "Hardware stopped");
  return CallbackReturn::SUCCESS;
}

hardware_interface::return_type ArmInterface::read(
  const rclcpp::Time & /*time*/, const rclcpp::Duration & /*period*/)
{
  // Open-loop servo actuators without position feedback mirror the last commanded positions.
  position_states_ = position_commands_;
  return hardware_interface::return_type::OK;
}

hardware_interface::return_type ArmInterface::write(
  const rclcpp::Time & /*time*/, const rclcpp::Duration & /*period*/)
{
  if (position_commands_ == prev_position_commands_) {
    return hardware_interface::return_type::OK;
  }

  int base = std::clamp(
    static_cast<int>(((position_commands_.at(0) + (M_PI / 2.0)) * 180.0) / M_PI), 0, 180);
  int shoulder = std::clamp(
    180 - static_cast<int>(((position_commands_.at(1) + (M_PI / 2.0)) * 180.0) / M_PI), 0, 180);
  int elbow = std::clamp(
    static_cast<int>(((position_commands_.at(2) + (M_PI / 2.0)) * 180.0) / M_PI), 0, 180);
  int gripper = std::clamp(
    static_cast<int>(((-position_commands_.at(3)) * 180.0) / (M_PI / 2.0)), 0, 180);

  prev_position_commands_ = position_commands_;

  std::array<int, 4> angles{base, shoulder, elbow, gripper};
  if (angles == prev_sent_angles_) {
    return hardware_interface::return_type::OK;
  }

  std::string msg =
    "b" + compensateZeros(base) + std::to_string(base) +
    ",s" + compensateZeros(shoulder) + std::to_string(shoulder) +
    ",e" + compensateZeros(elbow) + std::to_string(elbow) +
    ",g" + compensateZeros(gripper) + std::to_string(gripper) + ",";

  try {
    RCLCPP_INFO_STREAM(rclcpp::get_logger("ArmInterface"), "Sending new command: " << msg);
    arduino_.Write(msg);
    arduino_.DrainWriteBuffer();
  } catch (...) {
    RCLCPP_ERROR_STREAM(
      rclcpp::get_logger("ArmInterface"),
      "Something went wrong while sending message " << msg << " to port " << port_);
    return hardware_interface::return_type::ERROR;
  }

  prev_sent_angles_ = angles;
  return hardware_interface::return_type::OK;
}

}  // namespace arm_controller

PLUGINLIB_EXPORT_CLASS(arm_controller::ArmInterface, hardware_interface::SystemInterface)
