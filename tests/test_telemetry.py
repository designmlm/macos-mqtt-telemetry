import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch
import subprocess
import threading
import plistlib

import telemetry as t

FIXTURES = Path(__file__).parent / 'fixtures'
ROOT = Path(__file__).parents[1]


class Parsers(unittest.TestCase):
    def test_smc_all_seven(self):
        values = t.parse_smc((FIXTURES / 'smc.txt').read_text())
        self.assertEqual(set(values), set(t.KEYS.values()))
        self.assertEqual(values['fan_speed'], 2700)
        self.assertEqual(values['processor_power'], 8.25)

    def test_smc_partial_and_invalid(self):
        self.assertEqual(t.parse_smc('TC0P [sp78] 45.0\nTC1C [sp78] no data\nTC2C [sp78] error\nTCPS [sp78] 77'), {'cpu_package_temp': 45.0})

    @patch('telemetry.capture', return_value='TC0P [sp78] 45.0')
    def test_bulk_one_call(self, capture):
        self.assertEqual(t.sample_smc(t.DEFAULTS), {'cpu_package_temp': 45.0})
        capture.assert_called_once_with([t.DEFAULTS['smc_path'], '-l'], 5)

    @patch('telemetry.capture', return_value='')
    def test_no_smc(self, _):
        with self.assertRaises(ValueError):
            t.sample_smc(t.DEFAULTS)

    @patch('telemetry.capture')
    def test_per_key_missing_key(self, capture):
        capture.side_effect = [subprocess.TimeoutExpired('smc', 2), 'TC1C [sp78] 50'] + [''] * 5
        self.assertEqual(t.sample_smc({**t.DEFAULTS, 'smc_bulk': False}), {'core1_temp': 50.0})
        self.assertEqual(capture.call_count, 7)

    def test_latest_powerlog(self):
        values = t.parse_powerlog(FIXTURES / 'powerlog.csv')
        self.assertEqual(values['cpu_util'], 15)
        self.assertEqual(values['cpu_freq'], 1700)
        self.assertEqual(set(values), set(t.COLUMNS))

    def test_powerlog_partial_nan_corrected_header(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'data.csv'
            path.write_text('System Time,CPU Utilization(%),CPU Requested Frequency_0(MHz)\n12:00:00,NaN,1200\n')
            self.assertEqual(t.parse_powerlog(path), {'cpu_req_freq': 1200.0})
            path.write_text('System Time,CPU Utilization(%)\n12:00:00,NaN\n')
            with self.assertRaises(ValueError):
                t.parse_powerlog(path)

    @patch('telemetry.os.path.ismount', return_value=False)
    @patch('telemetry.os.statvfs')
    def test_unmounted_drive(self, statvfs, _):
        with self.assertRaises(ValueError):
            t.sample_ssd({'ssd_mount': '/Volumes/Test'})
        statvfs.assert_not_called()

    @patch('telemetry.os.path.ismount', return_value=True)
    @patch('telemetry.os.statvfs')
    def test_ssd_decimal_gb(self, statvfs, _):
        statvfs.return_value = Mock(f_bavail=500000, f_frsize=4096)
        self.assertEqual(t.sample_ssd({'ssd_mount': '/Volumes/Test'}), {'free_gb': 2.05})


class Config(unittest.TestCase):
    def test_example_config_and_defaults(self):
        cfg = t.load_config(ROOT / 'examples/config.example.json')
        self.assertEqual([cfg[k] for k in ('smc_interval', 'powerlog_interval', 'ssd_interval')], [30, 60, 600])
        self.assertTrue(cfg['mqtt']['tls'])
        self.assertEqual(set(t.jobs_for(cfg)), {'smc', 'powerlog'})

    def test_invalid_configs(self):
        for raw in ({'node_id': 'a/#'}, {'smc_interval': 0}, {'smc_interval': True},
                    {'ssd_mount': 'relative'}, {'mqtt': {'host': 'example.org', 'port': -1}},
                    {'mqtt': {'host': 'example.org', 'username': 'test'}},
                    {'smc_enabled': False, 'powerlog_enabled': False}, {'unknown': 1}):
            with self.subTest(raw=raw), tempfile.TemporaryDirectory() as tmp:
                path = Path(tmp) / 'config.json'
                path.write_text(json.dumps(raw))
                with self.assertRaises(ValueError):
                    t.load_config(path)

    def test_password_file_permissions(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'mqtt.secret'
            path.write_text('fixture-only\n')
            path.chmod(0o644)
            with self.assertRaises(ValueError):
                t.read_password(path)
            path.chmod(0o600)
            self.assertEqual(t.read_password(path), 'fixture-only')

    def test_plist(self):
        with (ROOT / 'examples/io.github.macos-mqtt-telemetry.plist').open('rb') as stream:
            config = plistlib.load(stream)
        self.assertIn('--publish', config['ProgramArguments'])
        self.assertTrue(config['KeepAlive'])


class MQTT(unittest.TestCase):
    def setUp(self):
        self.cfg = t.load_config(ROOT / 'examples/config.example.json')
        self.module = Mock()
        self.client = self.module.Client.return_value
        self.client.is_connected.return_value = True
        self.client.publish.return_value.is_published.return_value = True

    @patch('telemetry.read_password', return_value='fixture-only')
    def test_tls_and_qos(self, _):
        publisher = t.Publisher(self.cfg, self.module)
        self.client.tls_set.assert_called_once_with(ca_certs=None)
        self.client.username_pw_set.assert_called_once_with('telemetry', 'fixture-only')
        publisher.publish('smc', {'fan_speed': 2700})
        self.client.publish.assert_called_once_with('macos-telemetry/mac-server/smc',
            '{"fan_speed": 2700}', qos=1, retain=False)
        self.client.publish.return_value.wait_for_publish.assert_called_once_with(timeout=5)
        publisher.close()
        self.client.disconnect.assert_called_once()
        self.client.loop_stop.assert_called_once()

    @patch('telemetry.read_password', return_value='fixture-only')
    def test_disconnected_and_ack_timeout(self, _):
        publisher = t.Publisher(self.cfg, self.module)
        self.client.is_connected.return_value = False
        with self.assertRaises(RuntimeError):
            publisher.publish('smc', {})
        self.client.publish.assert_not_called()
        self.client.is_connected.return_value = True
        self.client.publish.return_value.is_published.return_value = False
        with self.assertRaises(RuntimeError):
            publisher.publish('smc', {})


class Scheduler(unittest.TestCase):
    def test_preview_once(self):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            result = t.run({'smc': (30, lambda: {'fan_speed': 2700})}, once=True)
        self.assertEqual(result, 0)
        self.assertEqual(json.loads(output.getvalue())['sample']['fan_speed'], 2700)

    def test_collector_failure_isolated(self):
        publisher = Mock()
        failing = Mock(side_effect=ValueError('not logged'))
        with self.assertLogs('telemetry', level='WARNING') as logs:
            result = t.run({'smc': (30, failing), 'ssd': (600, lambda: {'free_gb': 100})}, publisher, once=True)
        self.assertEqual(result, 1)
        publisher.publish.assert_called_once_with('ssd', {'free_gb': 100})
        self.assertNotIn('not logged', '\n'.join(logs.output))

    def test_stop(self):
        stop = threading.Event()
        stop.set()
        collect = Mock()
        self.assertEqual(t.run({'smc': (30, collect)}, stop=stop), 0)
        collect.assert_not_called()


if __name__ == '__main__':
    unittest.main()
