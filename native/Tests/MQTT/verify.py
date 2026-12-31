"""Loopback-only test against a temporary Mosquitto with disposable credentials."""
import json, os, socket, subprocess as sp, sys, tempfile, time
from pathlib import Path
with tempfile.TemporaryDirectory() as folder:
    root = Path(folder)
    with socket.socket() as s:
        s.bind(('127.0.0.1',0))
        port = str(s.getsockname()[1])
    n = os.cpu_count()
    creds = root/'passwords'
    sp.run(['mosquitto_passwd','-b','-c',str(creds),'test','temporary-local-test'],check=True)
    config = root/'broker.conf'
    config.write_text(f'listener {port} 127.0.0.1\nallow_anonymous false\npassword_file {creds}\npersistence false\n')
    # A cold start can take longer than the first live (non-retained) publish.
    log = root/'broker.log'
    with log.open('w') as output:
        server = sp.Popen(['mosquitto','-v','-c',str(config)],stderr=output)

    def wait_for(event):
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline and server.poll() is None:
            if event in log.read_text():
                return
            time.sleep(.05)
        raise RuntimeError(f'Missing {event} in test broker log: {log.read_text()}')

    sub = None
    try:
        wait_for(' running')
        command = ['mosquitto_sub','-h','127.0.0.1','-p',port,'-u','test','-P','temporary-local-test','-t','#','-v','-W','15']
        sub = sp.Popen(command+['-i','subset','-C','4'],stdout=sp.PIPE,text=True)
        wait_for('Sending SUBACK to subset')
        sp.run([sys.argv[1],port,'--subset'],check=True,timeout=22)
        received = dict(line.split(' ',1) for line in sub.communicate(timeout=17)[0].splitlines())
        assert set(received)=={'test/telemetry/powerlog','test/telemetry/drives/disk_test2/free_gb','homeassistant/sensor/swift_test/cpu_util/config','homeassistant/sensor/swift_test/disk_test2/config'}
        assert json.loads(received['test/telemetry/powerlog'])=={'cpu_util':13}
        assert json.loads(received['test/telemetry/drives/disk_test2/free_gb'])==200
        print('Verified filtered states and discovery on loopback')
        sub = sp.Popen(command+['-i','complete','-R','-C',str(n+23)],stdout=sp.PIPE,text=True)
        wait_for('Sending SUBACK to complete')
        sp.run([sys.argv[1],port],check=True,timeout=22)
        lines = sub.communicate(timeout=17)[0].splitlines()
        messages = {k:json.loads(v) for k,v in (line.split(' ',1) for line in lines)}
        assert len(messages)==n+23 and messages['test/telemetry/external_ssd_free_gb']==123.45
        assert messages['test/telemetry/drives/disk_test2/free_gb']==456.78
        assert messages['homeassistant/sensor/swift_test/disk_test2/config']['state_topic']=='test/telemetry/drives/disk_test2/free_gb'
        assert messages['test/telemetry/smc_data']['cpu_package_temp']==53.5
        assert messages['test/telemetry/powerlog']['cpu_freq']==1500
        retained = sp.check_output(command+['-C',str(n+19)],text=True,timeout=17).splitlines()
        assert len(retained)==n+19 and all(line.startswith('homeassistant/sensor/swift_test/') for line in retained)
        assert all(messages[line.split(' ',1)[0]]['state_topic'] in messages for line in retained)
        cpu = messages['test/telemetry/powerlog']
        assert cpu['cpu_base_pct']==93.75 and cpu['thread_low_mhz']==1400
        assert messages['test/telemetry/smc_data']['fan_pct']==25
        assert messages['test/telemetry/smc_data']['core_mean_c']==51.5
        assert messages['test/telemetry/smc_data']['core_peak_c']==52
        for key, value in [('battery_pct',82), ('charge_target_pct',70)]:
            assert messages['test/telemetry/smc_data'][key] == value
            cfg = messages[f'homeassistant/sensor/swift_test/{key}/config']
            assert cfg['unit_of_measurement'] == '%' and cfg['state_topic'] == 'test/telemetry/smc_data'
            assert cfg.get('device_class') == ('battery' if key == 'battery_pct' else None)
        keys = {'cpu_freq', 'cpu_util','cpu_base_pct','thread_low_mhz','thread_high_mhz'} | {f'logical_{i}_mhz' for i in range(n)}
        assert set(cpu)==keys
        for key in keys:
            cfg = messages[f'homeassistant/sensor/swift_test/{key}/config']
            assert cfg['unique_id']=='swift_test_'+key and cfg['expire_after']==180
            assert cfg['state_topic']=='test/telemetry/powerlog'
            assert cfg['value_template']=='{{ value_json.'+key+' | default(none) }}'
            if key not in ('cpu_util','cpu_base_pct'):
                assert cfg['device_class']=='frequency' and cfg['unit_of_measurement']=='MHz'
        assert len({json.loads(line.split(' ',1)[1])['unique_id'] for line in retained})==n+19
        print('Verified subscriber payloads, discovery mappings and retained configs')
    finally:
        if sub and sub.poll() is None:
            sub.terminate()
            sub.wait()
        server.terminate()
        server.wait()
