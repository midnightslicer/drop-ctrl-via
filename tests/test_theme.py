import importlib.machinery
import importlib.util
import os
import socket
import tempfile
import threading
import unittest
from pathlib import Path

HOST = Path(__file__).parent.parent / "host/drop-ctrl-theme"
loader = importlib.machinery.SourceFileLoader("theme", str(HOST))
theme = importlib.util.module_from_spec(importlib.util.spec_from_loader("theme", loader))
loader.exec_module(theme)


EFFECT = 2


class FakeKeyboard:
    """Answers VIA messages the way QMK 0.26.11's quantum/via.c does."""

    def __init__(self, effect=13, protocol=0x000C):
        self.values = {EFFECT: [effect], theme.COLOR: [0, 255]}
        self.protocol = protocol
        self.host, self.device = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
        self.thread = threading.Thread(target=self.serve, daemon=True)
        self.thread.start()

    def serve(self):
        while packet := self.device.recv(64):
            assert len(packet) == 33 and packet[0] == 0
            data = bytearray(packet[1:])
            if data[0] == theme.GET_PROTOCOL_VERSION:
                data[1:3] = self.protocol.to_bytes(2, "big")
            else:
                assert data[1] == theme.RGB_MATRIX_CHANNEL
                value = self.values[data[2]]
                if data[0] == theme.SET_VALUE:
                    value[:] = data[3 : 3 + len(value)]
                else:
                    data[3 : 3 + len(value)] = bytes(value)
            self.device.send(data)
        self.device.close()

    def close(self):
        self.host.close()
        self.thread.join()


class ThemeTest(unittest.TestCase):
    def keyboard(self, **options):
        keyboard = FakeKeyboard(**options)
        self.addCleanup(keyboard.close)
        return keyboard

    def test_changes_color_but_not_animation(self):
        keyboard = self.keyboard()
        theme.apply(keyboard.host.fileno(), theme.hue_saturation(theme.parse_color("#ff7a1a\n")))
        self.assertEqual(keyboard.values, {EFFECT: [13], theme.COLOR: [18, 229]})

    def test_leaves_lights_off(self):
        keyboard = self.keyboard(effect=0)
        theme.apply(keyboard.host.fileno(), theme.hue_saturation(theme.parse_color("00ff00")))
        self.assertEqual(keyboard.values, {EFFECT: [0], theme.COLOR: [85, 255]})

    def test_rejects_old_protocol(self):
        with self.assertRaises(theme.KeyboardError):
            theme.apply(self.keyboard(protocol=9).host.fileno(), (0, 0))

    def test_emboldens_soft_colors_but_not_grays(self):
        _, saturation = theme.hue_saturation(theme.parse_color("#8bcbb1"))
        self.assertGreater(theme.embolden(saturation), 190)
        self.assertEqual(theme.embolden(0), 0)
        self.assertEqual(theme.embolden(255), 255)

    def test_times_out(self):
        host, device = socket.socketpair(socket.AF_UNIX, socket.SOCK_SEQPACKET)
        self.addCleanup(host.close)
        self.addCleanup(device.close)
        with self.assertRaises(theme.KeyboardError):
            theme.request(host.fileno(), 1, echo=1, timeout=0.05)

    def test_rejects_bad_colors(self):
        for text in ("", "#fff", "{{ accent }}", "ff7a1a00"):
            with self.assertRaises(theme.KeyboardError):
                theme.parse_color(text)

    def test_finds_only_the_raw_interface(self):
        with tempfile.TemporaryDirectory() as root:
            nodes = {
                "hidraw0": ("0003:0000046D:00000942", theme.RAW_HID_USAGE),
                "hidraw1": (theme.HID_ID, bytes([0x05, 0x01, 0x09, 0x06])),
            }
            for name, (hid_id, descriptor) in nodes.items():
                device = Path(root, name, "device")
                device.mkdir(parents=True)
                (device / "uevent").write_text(f"DRIVER=hid-generic\nHID_ID={hid_id}\n")
                (device / "report_descriptor").write_bytes(descriptor)
            self.assertIsNone(theme.find_device(Path(root)))
            Path(root, "hidraw1/device/report_descriptor").write_bytes(theme.RAW_HID_USAGE + b"\xa1\x01")
            self.assertEqual(theme.find_device(Path(root)), Path("/dev/hidraw1"))


if __name__ == "__main__":
    unittest.main()
