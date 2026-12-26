"""Lightweight macOS telemetry collector for MQTT and Home Assistant."""
import argparse
import csv
import json
import logging
import math
import os
from pathlib import Path
import platform
import re
import signal
import stat
import subprocess
import tempfile
import threading
import time

KEYS = dict(zip(
    ('TC0P', 'TC1C', 'TC2C', 'TCSA', 'TPCD', 'F0Ac', 'PCPT'),
    ('cpu_package_temp', 'core1_temp', 'core2_temp', 'package_temp',
     'gpu_temp', 'fan_speed', 'processor_power'),
))
COLUMNS = {
    'cpu_util': 'CPU Utilization(%)',
    'cpu_freq': 'CPU Frequency_0(MHz)',
    'cpu_min_freq': 'CPU Min Frequency_0(MHz)',
    'cpu_max_freq': 'CPU Max Frequency_0(MHz)',
    'cpu_req_freq': 'CPU Requsted Frequency_0(MHz)',
}
NUMBER = r'[+-]?\d+(?:\.\d+)?'
DEFAULTS = {
    'node_id': 'mac-server', 'smc_path': '/usr/local/bin/smc',
    'powerlog_path': '/Applications/Intel_Power_Gadget/PowerLog',
    'ssd_mount': None, 'smc_interval': 30, 'powerlog_interval': 60,
    'ssd_interval': 600, 'smc_enabled': True, 'powerlog_enabled': True,
    'smc_bulk': True, 'mqtt': None,
}
MQTT_DEFAULTS = {'host': None, 'port': 8883, 'username': None,
                 'password_file': None, 'tls': True, 'ca_file': None}
LOG = logging.getLogger('telemetry')


def load_config(path):
    raw = json.loads(path.read_text())
    if not isinstance(raw, dict) or set(raw) - DEFAULTS.keys():
        raise ValueError('Unknown or invalid configuration keys')
    cfg = {**DEFAULTS, **raw}
    if not isinstance(cfg['node_id'], str) or not re.fullmatch(r'[a-z0-9][a-z0-9_-]{0,62}', cfg['node_id']):
        raise ValueError('node_id must be 1–63 lowercase letters, digits, hyphens or underscores')
    for key in ('smc_interval', 'powerlog_interval', 'ssd_interval'):
        if type(cfg[key]) is not int or cfg[key] < 5:
            raise ValueError(f'{key} must be an integer >= 5')
    for key in ('smc_enabled', 'powerlog_enabled', 'smc_bulk'):
        if type(cfg[key]) is not bool:
            raise ValueError(f'{key} must be a boolean')
    for key in ('smc_path', 'powerlog_path', 'ssd_mount'):
        value = cfg[key]
        if key == 'ssd_mount' and value is None:
            continue
        if not isinstance(value, str) or not Path(value).is_absolute():
            raise ValueError(f'{key} must be an absolute path')
    if cfg['mqtt'] is not None:
        raw = cfg['mqtt']
        if not isinstance(raw, dict) or set(raw) - MQTT_DEFAULTS.keys():
            raise ValueError('Unknown or invalid MQTT settings')
        mqtt = {**MQTT_DEFAULTS, **raw}
        if not isinstance(mqtt['host'], str) or not mqtt['host'].strip():
            raise ValueError('MQTT host is required')
        if type(mqtt['port']) is not int or not 1 <= mqtt['port'] <= 65535:
            raise ValueError('Invalid MQTT port')
        if type(mqtt['tls']) is not bool:
            raise ValueError('MQTT tls must be boolean')
        if mqtt['ca_file'] and not mqtt['tls']:
            raise ValueError('ca_file requires TLS')
        for key in ('username', 'password_file', 'ca_file'):
            if mqtt[key] is not None and (not isinstance(mqtt[key], str) or not mqtt[key]):
                raise ValueError(f'Invalid MQTT {key}')
        if bool(mqtt['username']) != bool(mqtt['password_file']):
            raise ValueError('MQTT username and password_file must be set together')
        for key in ('password_file', 'ca_file'):
            if mqtt[key]:
                mqtt[key] = str((path.parent / mqtt[key]).resolve())
        cfg['mqtt'] = mqtt
    if not (cfg['smc_enabled'] or cfg['powerlog_enabled'] or cfg['ssd_mount']):
        raise ValueError('Enable at least one collector')
    return cfg


def capture(command, timeout):
    return subprocess.check_output(command, text=True, timeout=timeout,
                                   stderr=subprocess.DEVNULL)


def parse_smc(output):
    values = {}
    for line in output.splitlines():
        match = re.match(r'^\s*(\w{4})\s+\[[^\]]+\]\s+(.+)$', line)
        if not match or match[1] not in KEYS:
            continue
        key, reading = match.groups()
        if 'error' in reading.lower() or 'no data' in reading.lower():
            continue
        number = re.match(rf'^({NUMBER})(?=\s|[A-Za-z°]|$)', reading)
        if key == 'F0Ac' and number is None:
            number = re.search(rf'({NUMBER})\s*RPM\b', reading)
        if number and math.isfinite(float(number[1])):
            values[KEYS[key]] = float(number[1])
    return values


def sample_smc(cfg):
    values = {}
    if cfg['smc_bulk']:
        values = parse_smc(capture([cfg['smc_path'], '-l'], 5))
    else:
        for key in KEYS:
            try:
                values.update(parse_smc(capture([cfg['smc_path'], '-k', key, '-r'], 2)))
            except subprocess.SubprocessError:
                continue
    if not values:
        raise ValueError('No supported SMC readings')
    return values


def parse_powerlog(path):
    latest = None
    with path.open(newline='') as stream:
        for row in csv.DictReader(stream):
            if not re.fullmatch(r'\d{2}:\d{2}:\d{2}(?::\d+)?', row.get('System Time') or ''):
                continue
            sample = {}
            for name, column in COLUMNS.items():
                try:
                    value = float(row.get(column) or row.get(column.replace('Requsted', 'Requested')) or '')
                except (TypeError, ValueError):
                    continue
                if math.isfinite(value):
                    sample[name] = value
            if sample:
                latest = sample
    if latest is None:
        raise ValueError('PowerLog returned no supported sample')
    return latest


def sample_powerlog(cfg):
    with tempfile.TemporaryDirectory(prefix='macos-telemetry-') as directory:
        path = Path(directory) / 'sample.csv'
        capture([cfg['powerlog_path'], '-duration', '1', '-file', str(path),
                 '-resolution', '1000'], 8)
        return parse_powerlog(path)


def sample_ssd(cfg):
    # Check the volume is really mounted: a missing drive must not report root free space.
    mount = cfg['ssd_mount']
    if not os.path.ismount(mount):
        raise ValueError('Configured SSD mount is not mounted')
    fs = os.statvfs(mount)
    return {'free_gb': round(fs.f_bavail * fs.f_frsize / 10**9, 2)}


def state_topic(cfg, collector):
    return f"macos-telemetry/{cfg['node_id']}/{collector}"


def read_password(path):
    with open(path, encoding='utf-8') as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_mode & 0o077:
            raise ValueError('Password file must be a private regular file (chmod 600)')
        value = stream.read().rstrip('\r\n')
    if not value:
        raise ValueError('MQTT password file is empty')
    return value


class Publisher:
    """One reusable MQTT connection; no credentials in process arguments."""
    def __init__(self, cfg, mqtt_module=None):
        if mqtt_module is None:
            import paho.mqtt.client as mqtt_module
        self.cfg = cfg
        settings = cfg['mqtt']
        self.client = mqtt_module.Client(mqtt_module.CallbackAPIVersion.VERSION2,
                                         client_id='macos-telemetry-' + cfg['node_id'])
        if settings['username']:
            self.client.username_pw_set(settings['username'], read_password(settings['password_file']))
        if settings['tls']:
            self.client.tls_set(ca_certs=settings['ca_file'])
        self.client.reconnect_delay_set(min_delay=1, max_delay=60)
        self.client.connect_async(settings['host'], settings['port'], keepalive=60)
        self.client.loop_start()

    def publish(self, collector, sample):
        if not self.client.is_connected():
            raise RuntimeError('MQTT not connected; will retry next interval')
        message = self.client.publish(state_topic(self.cfg, collector),
                                      json.dumps(sample, allow_nan=False),
                                      qos=1, retain=False)
        message.wait_for_publish(timeout=5)
        if not message.is_published():
            raise RuntimeError('MQTT acknowledgement timed out')

    def close(self):
        self.client.disconnect()
        self.client.loop_stop()


def jobs_for(cfg):
    jobs = {}
    if cfg['smc_enabled']:
        jobs['smc'] = (cfg['smc_interval'], lambda: sample_smc(cfg))
    if cfg['powerlog_enabled']:
        jobs['powerlog'] = (cfg['powerlog_interval'], lambda: sample_powerlog(cfg))
    if cfg['ssd_mount']:
        jobs['ssd'] = (cfg['ssd_interval'], lambda: sample_ssd(cfg))
    return jobs


def run(jobs, publisher=None, once=False, stop=None):
    stop = stop or threading.Event()
    due = dict.fromkeys(jobs, time.monotonic())
    errors = 0
    while not stop.is_set():
        for name, (interval, collect) in jobs.items():
            if stop.is_set():
                break
            now = time.monotonic()
            if now < due[name]:
                continue
            try:
                sample = collect()
                if publisher:
                    publisher.publish(name, sample)
                else:
                    print(json.dumps({'collector': name, 'sample': sample}, allow_nan=False), flush=True)
            except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
                # Exceptions from subprocesses may embed paths or arguments. Avoid logging them.
                LOG.warning('%s failed (%s)', name, type(exc).__name__)
                errors += 1
            now = time.monotonic()
            due[name] += interval * (1 + int((now - due[name]) // interval))
        if once:
            return int(errors > 0)
        if not stop.is_set():
            stop.wait(max(0, min(due.values()) - time.monotonic()))
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--config', required=True, type=Path)
    parser.add_argument('--publish', action='store_true', help='Enable MQTT; default is local preview')
    parser.add_argument('--once', action='store_true', help='Collect each enabled group once')
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format='%(asctime)s %(levelname)s %(message)s')
    if platform.system() != 'Darwin':
        parser.error('Live collection requires macOS; unit tests run on other platforms')
    try:
        cfg = load_config(args.config)
        if args.publish and cfg['mqtt'] is None:
            raise ValueError('MQTT settings required with --publish')
        stop = threading.Event()
        for sig in (signal.SIGINT, signal.SIGTERM):
            signal.signal(sig, lambda *_: stop.set())
        publisher = Publisher(cfg) if args.publish else None
    except (OSError, ValueError, ImportError) as exc:
        # Configuration errors contain only field names, never secret contents.
        LOG.error('Initialisation failed (%s); check configuration and dependencies', type(exc).__name__)
        return 2
    try:
        if publisher:
            # Give initial asynchronous connect a short chance; a daemon continues retrying.
            deadline = time.monotonic() + 10
            while not publisher.client.is_connected() and not stop.is_set() and time.monotonic() < deadline:
                stop.wait(0.1)
        return run(jobs_for(cfg), publisher, args.once, stop)
    finally:
        if publisher:
            publisher.close()


if __name__ == '__main__':
    raise SystemExit(main())
