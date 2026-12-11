#!/usr/bin/env python3
import rclpy
from rclpy.node import Node
from std_msgs.msg import String
import serial


class SimpleSerialReceiver(Node):
    """Reads lines from Serial and publishes them on 'serial_receiver'."""

    def __init__(self):
        super().__init__("simple_serial_receiver")

        self.declare_parameter("port", "/dev/ttyACM0")
        self.declare_parameter("baudrate", 115200)

        self.port_ = self.get_parameter("port").value
        self.baudrate_ = self.get_parameter("baudrate").value

        self.pub_ = self.create_publisher(String, "serial_receiver", 10)
        self.arduino_ = serial.Serial(port=self.port_, baudrate=self.baudrate_, timeout=0.1)
        self.timer_ = self.create_timer(0.01, self.timerCallback)
        self.get_logger().info(f"Serial receiver connected to {self.port_} at {self.baudrate_}")

    def timerCallback(self):
        if rclpy.ok() and self.arduino_.is_open:
            data = self.arduino_.readline()
            try:
                decoded = data.decode("utf-8").strip()
            except UnicodeDecodeError:
                return
            if decoded:
                msg = String()
                msg.data = decoded
                self.pub_.publish(msg)


def main():
    rclpy.init()
    node = SimpleSerialReceiver()
    try:
        rclpy.spin(node)
    finally:
        if node.arduino_.is_open:
            node.arduino_.close()
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
