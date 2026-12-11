#include <memory>

#include <arm_msgs/srv/euler_to_quaternion.hpp>
#include <arm_msgs/srv/quaternion_to_euler.hpp>
#include <rclcpp/rclcpp.hpp>
#include <tf2/LinearMath/Matrix3x3.h>
#include <tf2/LinearMath/Quaternion.h>

using namespace std::placeholders;

/**
 * @brief Provides ROS 2 services to convert between Euler angles and Quaternions.
 */
class AnglesConverter : public rclcpp::Node
{
public:
  AnglesConverter()
  : Node("angles_converter")
  {
    euler_to_quaternion_ = create_service<arm_msgs::srv::EulerToQuaternion>(
      "euler_to_quaternion",
      std::bind(&AnglesConverter::eulerToQuaternionCallback, this, _1, _2));
    quaternion_to_euler_ = create_service<arm_msgs::srv::QuaternionToEuler>(
      "quaternion_to_euler",
      std::bind(&AnglesConverter::quaternionToEulerCallback, this, _1, _2));
    RCLCPP_INFO(
      get_logger(),
      "Angle conversion services ready (/euler_to_quaternion, /quaternion_to_euler)");
  }

private:
  rclcpp::Service<arm_msgs::srv::EulerToQuaternion>::SharedPtr euler_to_quaternion_;
  rclcpp::Service<arm_msgs::srv::QuaternionToEuler>::SharedPtr quaternion_to_euler_;

  void eulerToQuaternionCallback(
    const std::shared_ptr<arm_msgs::srv::EulerToQuaternion::Request> req,
    const std::shared_ptr<arm_msgs::srv::EulerToQuaternion::Response> res)
  {
    RCLCPP_INFO(
      get_logger(),
      "Requested to convert euler angles roll: %.4f, pitch: %.4f, yaw: %.4f into a quaternion.",
      req->roll, req->pitch, req->yaw);
    tf2::Quaternion q;
    q.setRPY(req->roll, req->pitch, req->yaw);
    q.normalize();
    res->x = q.getX();
    res->y = q.getY();
    res->z = q.getZ();
    res->w = q.getW();
  }

  void quaternionToEulerCallback(
    const std::shared_ptr<arm_msgs::srv::QuaternionToEuler::Request> req,
    const std::shared_ptr<arm_msgs::srv::QuaternionToEuler::Response> res)
  {
    RCLCPP_INFO(
      get_logger(),
      "Requested to convert quaternion x: %.4f, y: %.4f, z: %.4f, w: %.4f into euler angles.",
      req->x, req->y, req->z, req->w);
    tf2::Quaternion q(req->x, req->y, req->z, req->w);
    tf2::Matrix3x3 m(q);
    m.getRPY(res->roll, res->pitch, res->yaw);
  }
};

int main(int argc, char * argv[])
{
  rclcpp::init(argc, argv);
  auto node = std::make_shared<AnglesConverter>();
  rclcpp::spin(node);
  rclcpp::shutdown();
  return 0;
}
