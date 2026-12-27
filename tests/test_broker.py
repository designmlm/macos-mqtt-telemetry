"""Loopback-only Mosquitto tests. No user broker settings are read."""
import json
import os
import socket
import subprocess
import sys
import time
import unittest
from pathlib import Path

import telemetry as t


def wait(predicate):
    deadline = time.monotonic() + 12
    while time.monotonic() < deadline:
        if predicate():
            return
        time.sleep(.05)
    raise AssertionError('Broker test timed out')


@unittest.skipUnless(os.getenv('RUN_MQTT_TESTS') == '1', 'set RUN_MQTT_TESTS=1 with Mosquitto installed')
class BrokerTests(unittest.TestCase):
    def start(self):
        self.broker = subprocess.Popen(['mosquitto', '-p', str(self.port)],
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.addCleanup(self.stop_broker)
        def ready():
            if self.broker.poll() is not None:
                raise RuntimeError('Test broker failed to start')
            try:
                with socket.create_connection(('127.0.0.1', self.port), timeout=.2):
                    return True
            except OSError:
                return False
        wait(ready)

    def stop_broker(self):
        if self.broker.poll() is None:
            self.broker.terminate()
            self.broker.wait(timeout=5)

    def setUp(self):
        import paho.mqtt.client as mqtt
        with socket.socket() as sock:
            sock.bind(('127.0.0.1', 0))
            self.port = sock.getsockname()[1]
        self.cfg = {**t.DEFAULTS, 'node_id': 'test', 'discovery': True,
                    'mqtt': {**t.MQTT_DEFAULTS, 'host': '127.0.0.1', 'port': self.port, 'tls': False}}
        self.start()
        self.messages = []
        self.sub = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
        self.sub.on_message = lambda c, u, m: self.messages.append((m.topic, m.payload.decode()))
        self.sub.on_connect = lambda c, u, f, r, p: c.subscribe('#', qos=1)
        self.sub.connect('127.0.0.1', self.port)
        self.sub.loop_start()
        self.addCleanup(self.sub.loop_stop)
        self.addCleanup(self.sub.disconnect)
        wait(self.sub.is_connected)
        self.status = t.state_topic(self.cfg, 'availability')

    def test_session_and_reconnect(self):
        pub = t.Publisher(self.cfg)
        self.addCleanup(pub.close)
        wait(lambda: (self.status, 'online') in self.messages)
        pub.publish('smc', {'fan_speed': 2700})
        pub.report('smc', {'fan_speed': 2700})
        wait(lambda: any(k.endswith('/health/smc') for k, v in self.messages))
        self.assertIn((t.state_topic(self.cfg, 'smc'), '{"fan_speed": 2700}'), self.messages)
        self.assertTrue(any(k.endswith('/fan_speed/config') for k, v in self.messages))
        probe = t.Publisher(self.cfg, probe=True)
        wait(probe.client.is_connected)
        probe.close()
        self.assertEqual(pub.generation, 1)
        self.assertTrue(pub.client.is_connected())
        self.stop_broker()
        wait(lambda: not pub.client.is_connected())
        self.messages.clear()
        self.start()
        wait(lambda: pub.generation >= 2 and self.sub.is_connected())
        pub.publish('smc', {'fan_speed': 3000})
        wait(lambda: any(k.endswith('/fan_speed/config') for k, v in self.messages))
        pub.close()
        wait(lambda: (self.status, 'offline') in self.messages)

    def test_abrupt_exit(self):
        script = ('import sys,json,time,telemetry; '
                  'pub=telemetry.Publisher(json.loads(sys.argv[1])); time.sleep(30)')
        proc = subprocess.Popen([sys.executable, '-c', script, json.dumps(self.cfg)],
                                cwd=Path(__file__).resolve().parents[1])
        try:
            wait(lambda: (self.status, 'online') in self.messages)
        finally:
            proc.kill()
            proc.wait(timeout=5)
        wait(lambda: (self.status, 'offline') in self.messages)
