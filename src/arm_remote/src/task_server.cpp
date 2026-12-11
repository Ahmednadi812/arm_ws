#include <functional>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

#include <arm_msgs/action/arm_task.hpp>
#include <moveit/move_group_interface/move_group_interface.h>
#include <rclcpp/rclcpp.hpp>
#include <rclcpp_action/rclcpp_action.hpp>
#include <rclcpp_components/register_node_macro.hpp>

using namespace std::placeholders;

namespace arm_remote
{

/**
 * @brief MoveIt 2 action server executing predefined manipulator tasks (Home, Pick, Sleep).
 */
class TaskServer : public rclcpp::Node
{
public:
  explicit TaskServer(const rclcpp::NodeOptions & options = rclcpp::NodeOptions())
  : Node("task_server", options)
  {
    RCLCPP_INFO(get_logger(), "Starting the Arm Task Server");
    action_server_ = rclcpp_action::create_server<arm_msgs::action::ArmTask>(
      this,
      "task_server",
      std::bind(&TaskServer::goalCallback, this, _1, _2),
      std::bind(&TaskServer::cancelCallback, this, _1),
      std::bind(&TaskServer::acceptedCallback, this, _1));
  }

private:
  rclcpp_action::Server<arm_msgs::action::ArmTask>::SharedPtr action_server_;
  std::shared_ptr<moveit::planning_interface::MoveGroupInterface> arm_move_group_;
  std::shared_ptr<moveit::planning_interface::MoveGroupInterface> gripper_move_group_;
  std::once_flag move_groups_init_flag_;

  void ensureMoveGroupsInitialized()
  {
    std::call_once(
      move_groups_init_flag_,
      [this]() {
        arm_move_group_ = std::make_shared<moveit::planning_interface::MoveGroupInterface>(
          shared_from_this(), "arm");
        arm_move_group_->setMaxVelocityScalingFactor(0.5);
        arm_move_group_->setMaxAccelerationScalingFactor(0.5);

        gripper_move_group_ = std::make_shared<moveit::planning_interface::MoveGroupInterface>(
          shared_from_this(), "gripper");
        gripper_move_group_->setMaxVelocityScalingFactor(0.5);
        gripper_move_group_->setMaxAccelerationScalingFactor(0.5);
      });
  }

  rclcpp_action::GoalResponse goalCallback(
    const rclcpp_action::GoalUUID & /*uuid*/,
    std::shared_ptr<const arm_msgs::action::ArmTask::Goal> goal)
  {
    RCLCPP_INFO(get_logger(), "Received goal request with task_number %d", goal->task_number);
    return rclcpp_action::GoalResponse::ACCEPT_AND_EXECUTE;
  }

  rclcpp_action::CancelResponse cancelCallback(
    const std::shared_ptr<rclcpp_action::ServerGoalHandle<arm_msgs::action::ArmTask>> /*goal_handle*/)
  {
    RCLCPP_INFO(get_logger(), "Received request to cancel goal");
    if (arm_move_group_) {
      arm_move_group_->stop();
    }
    if (gripper_move_group_) {
      gripper_move_group_->stop();
    }
    return rclcpp_action::CancelResponse::ACCEPT;
  }

  void acceptedCallback(
    const std::shared_ptr<rclcpp_action::ServerGoalHandle<arm_msgs::action::ArmTask>> goal_handle)
  {
    std::thread{std::bind(&TaskServer::execute, this, _1), goal_handle}.detach();
  }

  void execute(
    const std::shared_ptr<rclcpp_action::ServerGoalHandle<arm_msgs::action::ArmTask>> goal_handle)
  {
    RCLCPP_INFO(get_logger(), "Executing goal");
    auto feedback = std::make_shared<arm_msgs::action::ArmTask::Feedback>();
    auto result = std::make_shared<arm_msgs::action::ArmTask::Result>();

    ensureMoveGroupsInitialized();

    const int task_number = goal_handle->get_goal()->task_number;
    std::vector<double> arm_joint_goal;
    std::vector<double> gripper_joint_goal;

    if (task_number == 0) {
      arm_joint_goal = {0.0, 0.0, 0.0};
      gripper_joint_goal = {-0.7, 0.7};
    } else if (task_number == 1) {
      arm_joint_goal = {-1.14, -0.6, -0.07};
      gripper_joint_goal = {0.0, 0.0};
    } else if (task_number == 2) {
      arm_joint_goal = {-1.57, 0.0, -0.9};
      gripper_joint_goal = {0.0, 0.0};
    } else if (task_number == 3) {
      arm_joint_goal = {0.7, -0.45, -0.25};
      gripper_joint_goal = {-0.7, 0.7};
    } else {
      RCLCPP_ERROR(
        get_logger(), "Invalid task_number: %d (expected 0, 1, 2, or 3)", task_number);
      result->success = false;
      goal_handle->abort(result);
      return;
    }

    feedback->percentage = 10;
    goal_handle->publish_feedback(feedback);

    const bool arm_within_bounds = arm_move_group_->setJointValueTarget(arm_joint_goal);
    const bool gripper_within_bounds = gripper_move_group_->setJointValueTarget(gripper_joint_goal);
    if (!arm_within_bounds || !gripper_within_bounds) {
      RCLCPP_WARN(get_logger(), "Target joint position(s) were outside of limits");
      result->success = false;
      goal_handle->abort(result);
      return;
    }

    arm_move_group_->setStartStateToCurrentState();
    moveit::planning_interface::MoveGroupInterface::Plan arm_plan;
    if (arm_move_group_->plan(arm_plan) != moveit::core::MoveItErrorCode::SUCCESS) {
      RCLCPP_ERROR(get_logger(), "Arm planner failed to find a valid trajectory");
      result->success = false;
      goal_handle->abort(result);
      return;
    }

    if (arm_move_group_->execute(arm_plan) != moveit::core::MoveItErrorCode::SUCCESS) {
      if (goal_handle->is_canceling()) {
        result->success = false;
        goal_handle->canceled(result);
        return;
      }
      RCLCPP_ERROR(get_logger(), "Arm trajectory execution failed");
      result->success = false;
      goal_handle->abort(result);
      return;
    }

    feedback->percentage = 50;
    goal_handle->publish_feedback(feedback);

    gripper_move_group_->setStartStateToCurrentState();
    gripper_move_group_->setJointValueTarget(gripper_joint_goal);
    moveit::planning_interface::MoveGroupInterface::Plan gripper_plan;
    if (gripper_move_group_->plan(gripper_plan) != moveit::core::MoveItErrorCode::SUCCESS) {
      RCLCPP_ERROR(get_logger(), "Gripper planner failed to find a valid trajectory");
      result->success = false;
      goal_handle->abort(result);
      return;
    }

    if (gripper_move_group_->execute(gripper_plan) != moveit::core::MoveItErrorCode::SUCCESS) {
      if (goal_handle->is_canceling()) {
        result->success = false;
        goal_handle->canceled(result);
        return;
      }
      RCLCPP_ERROR(get_logger(), "Gripper trajectory execution failed");
      result->success = false;
      goal_handle->abort(result);
      return;
    }

    feedback->percentage = 100;
    goal_handle->publish_feedback(feedback);

    result->success = true;
    goal_handle->succeed(result);
    RCLCPP_INFO(get_logger(), "Goal succeeded for task_number %d", task_number);
  }
};

}  // namespace arm_remote

RCLCPP_COMPONENTS_REGISTER_NODE(arm_remote::TaskServer)
