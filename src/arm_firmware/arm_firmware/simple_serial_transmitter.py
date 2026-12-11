#!/usr/bin/env python3
import rclpy
from rclpy.node import Node
from std_msgs.msg import String
import serial


class SimpleSerialTransmitter(Node):
    """Subscribes to 'serial_transmitter' and forwards string commands over Serial."""

    def __init__(self):
        super().__init__("simple_serial_transmitter")

        self.declare_parameter("port", "/dev/ttyACM0")
        self.declare_parameter("baudrate", 115200)

        self.port_ = self.get_parameter("port").value
        self.baudrate_ = self.get_parameter("baudrate").value

        self.arduino_ = serial.Serial(port=self.port_, baudrate=self.baudrate_, timeout=0.1)
        self.sub_ = self.create_subscription(String, "serial_transmitter", self.msgCallback, 10)
        self.get_logger().info(f"Serial transmitter connected to {self.port_} at {self.baudrate_}")

    def msgCallback(self, msg: String):
        self.get_logger().info(f"New message received, publishing on serial: {msg.data}")
        self.arduino_.write(msg.data.encode("utf-8"))


def main():
    rclpy.init()
    node = SimpleSerialTransmitter()
    try:
        rclpy.spin(node)
    finally:
        if node.arduino_.is_open:
            node.arduino_.close()
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
