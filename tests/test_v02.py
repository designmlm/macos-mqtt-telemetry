import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

import telemetry as t


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.cfg = {**t.DEFAULTS, 'mqtt': {**t.MQTT_DEFAULTS, 'host': 'localhost', 'tls': False}}
        self.module = Mock()
        self.client = self.module.Client.return_value
        self.client.is_connected.return_value = True
        self.client.publish.return_value.is_published.return_value = True

    def test_bad_suffixes(self):
        for raw in ['1e309', '1e2', '65.4oops', '0x00', '45 W', '45.0 C error', '45 bad']:
            with self.subTest(raw=raw):
                self.assertEqual(t.parse_smc('TC0P [sp78] ' + raw), {})

    def test_smc_units(self):
        data = 'TC0P [sp78] 65.5°C (bytes 41 80)\nF0Ac [fpe2] 2800 RPM\nPCPT [flt ] 8 W'
        self.assertEqual(t.parse_smc(data), dict(cpu_package_temp=65.5, fan_speed=2800, processor_power=8))
        self.assertEqual(t.parse_smc('F0Ac [fpe2] -2 RPM'), {})

    def test_discovery_boolean(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'config.json'
            path.write_text('{"discovery":"false"}')
            with self.assertRaises(ValueError):
                t.load_config(path)

    def test_metadata(self):
        ids = set()
        for group, keys in t.GROUPS.items():
            for key in keys:
                topic, d = t.discovery_message(self.cfg, group, key)
                ids.add(d['unique_id'])
                self.assertTrue(topic.endswith('/' + key + '/config'))
                self.assertEqual(d['expire_after'], self.cfg[group + '_interval'] * 3)
                self.assertEqual(d['state_topic'], t.state_topic(self.cfg, group))
                self.assertIn(key, d['value_template'])
        self.assertEqual(len(ids), 13)

    def test_health(self):
        self.assertEqual(t.health('smc', {})['status'], 'error')
        result = t.health('smc', {'fan_speed': 0})
        self.assertEqual(result['status'], 'partial')
        self.assertNotIn('fan_speed', result['missing'])
        self.assertEqual(t.health('ssd', {'free_gb': 0})['status'], 'ok')

    def test_will_and_clean_stop(self):
        pub = t.Publisher(self.cfg, self.module)
        topic = t.state_topic(self.cfg, 'availability')
        self.client.will_set.assert_called_once_with(topic, 'offline', qos=1, retain=True)
        self.client.on_connect(self.client, None, None, Mock(is_failure=False), None)
        self.client.publish.assert_called_with(topic, 'online', qos=1, retain=True)
        pub.close()
        self.client.publish.assert_called_with(topic, 'offline', qos=1, retain=True)

    def test_once_has_no_status_or_discovery(self):
        pub = t.Publisher({**self.cfg, 'discovery': True}, self.module, daemon=False)
        pub.publish('smc', {'fan_speed': 1})
        pub.report('smc', {})
        pub.close()
        self.client.will_set.assert_not_called()
        self.assertEqual(self.client.publish.call_count, 1)
        self.assertTrue(self.module.Client.call_args.kwargs['client_id'].startswith('probe-'))

    def test_discovery_cache_and_reconnect(self):
        pub = t.Publisher({**self.cfg, 'discovery': True}, self.module)
        for _ in range(2):
            self.client.on_connect(self.client, None, None, Mock(is_failure=False), None)
            for _ in range(2):
                pub.publish('smc', {'fan_speed': 1234})
        calls = [c for c in self.client.publish.call_args_list if c.args[0].startswith('homeassistant/')]
        self.assertEqual(len(calls), 2)
        self.assertTrue(all(c.kwargs['retain'] for c in calls))

    @patch('telemetry.platform.system', return_value='Darwin')
    @patch('telemetry.Publisher')
    @patch('telemetry.sample_smc', return_value={'fan_speed': 1234})
    def test_doctor_read_only(self, sample, publisher, platform):
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(t.doctor({**self.cfg, 'powerlog_enabled': False}), 0)
        publisher.return_value.publish.assert_not_called()
        self.assertTrue(publisher.call_args.kwargs['probe'])

    def test_collector_error_reporting(self):
        pub = Mock()
        with self.assertLogs('telemetry'):
            t.run({'smc': (30, Mock(side_effect=ValueError()))}, pub, once=True)
        pub.report.assert_called_once_with('smc', {})

    def test_log_rotation(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'telemetry.log'
            handler = t.rotating_log(path)
            try:
                self.assertEqual(handler.maxBytes, 1048576)
                handler.maxBytes = 32
                for n in range(10):
                    handler.emit(t.LOG.makeRecord('test', 30, '', 0, 'test warning %d', (n,), None))
                self.assertEqual(len(list(Path(tmp).glob('telemetry.log*'))), 4)
            finally:
                handler.close()
