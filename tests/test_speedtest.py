"""Router speed-test checks. All network and modem operations are simulated."""
import fcntl
import importlib.machinery
import importlib.util
import io
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

SOURCE = Path(__file__).resolve().parents[1] / "web/router/f50pro-speed"
loader = importlib.machinery.SourceFileLoader("f50_speed", str(SOURCE))
speed = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(speed)


class TestCellularSpeed(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        run = patch.object(speed, "RUN", Path(tmp.name))
        run.start()
        sites = patch.object(speed, "EXTRA_SITES", Path(tmp.name) / "sites.json")
        sites.start()
        self.addCleanup(sites.stop)
        self.addCleanup(run.stop)

    def test_status_and_invalid_start_never_launch(self):
        link = ("sipa_eth8", "1")
        with patch.object(speed, "endpoint", return_value=link), patch.object(speed.subprocess, "Popen") as launch:
            self.assertEqual(speed.rpc("status", {})["phase"], "idle")
            with self.assertRaises(speed.TestError):
                speed.rpc("start", {"mode": "other"})
            speed.save({"running": True, "phase": "download", "current": speed.uplink(link)})
            self.assertEqual(speed.rpc("status", {})["phase"], "error")
            launch.assert_not_called()

    def test_concurrent_client_cannot_replace_job_or_stop_wrong_id(self):
        speed.save({"id": "active", "running": True})
        with (speed.RUN / "lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            self.assertEqual(speed.rpc("start", {"mode": "standard"})["id"], "active")
            speed.rpc("stop", {"id": "previous"})
            self.assertEqual(speed.read("stop"), "")
            speed.rpc("stop", {"id": "active"})
            with self.assertRaises(InterruptedError):
                speed.check({"id": "active"}, ("sipa_eth8", "1"))

    def test_default_route_and_sim_changes(self):
        cellular = "sipa_eth8 00000000 0 0001 0 0 10 00000000\n"
        relay = "wlan0 00000000 0 0003 0 0 5 00000000\n"
        with patch.object(Path, "read_text", return_value="header\n" + cellular + relay):
            self.assertEqual(speed.endpoint(), ("wlan0", ""))
        with patch.object(Path, "read_text", side_effect=["header\n" + cellular + relay.replace("5 ", "50 "), "1"]):
            self.assertEqual(speed.endpoint()[0], "sipa_eth8")
        with patch.object(Path, "read_text", side_effect=["header\n" + cellular, "1"]):
            self.assertEqual(speed.endpoint(), ("sipa_eth8", "1"))
        with patch.object(speed, "endpoint", return_value=("sipa_eth0", "0")):
            with self.assertRaises(speed.TestError):
                speed.check({"id": "active"}, ("sipa_eth8", "1"))

    def test_validates_response_before_counting_bytes(self):
        def decode(data, phase):
            proc = Mock(stdout=io.BytesIO(data))
            proc.wait.return_value = 0
            return speed.decode(proc, speed.SITES[0], 0, phase, 64)
        self.assertEqual(decode(b"test=test|200|9|0|0.023|222.68.195.1", "latency"), 23)
        self.assertEqual(decode(b"size=64|200|7|64|0.1|222.68.195.1", "upload"), 64)
        for raw, phase in [(b"size=9|200|6|64|0.1|222.68.195.1", "upload"),
                           (b"|200|63|0|0.1|222.68.195.1", "download"),
                           (b"|200|64|0|0.1|192.0.2.1", "download"),
                           (b"|302|64|0|0.1|222.68.195.1", "download")]:
            with self.assertRaises(speed.TestError):
                decode(raw, phase)

    def test_preset_totals_and_upload_timing(self):
        for mode, cap in [("quick", 4_000_000), ("standard", 40_000_000)]:
            _, down, up = speed.PRESETS[mode]
            total = speed.LANES * (down + up)
            self.assertLess(total, cap)
            for first in (0.01, 0.6, 2.0):
                state = {}
                with patch.object(speed, "transfer", side_effect=[first, 0.5]) as send:
                    speed.upload(state, (), speed.SITES[0], down, up, total)
                size = sum(call.args[3] for call in send.call_args_list)
                self.assertLessEqual(size, up)
                self.assertEqual(send.call_count, 1 if first >= 1.5 else 2)
                duration = first + (0.5 if send.call_count == 2 else 0)
                self.assertEqual(state["upload"], round(size * 4 * 8 / duration / 1e6, 2))

    def test_upload_timeout_preserves_completed_measurements(self):
        state = {"download": 32.99}
        with patch.object(speed, "transfer", side_effect=[1.0, speed.TestError("timeout")]):
            with self.assertRaises(speed.TestError):
                speed.upload(state, (), speed.SITES[0], 505544, 262144, 3070752)
        self.assertEqual(state, {"download": 32.99, "upload": 2.1})

    def test_carrier_selection_prefers_matching_network_and_degrades_in_order(self):
        for plmn, expected in [("46011", "ct"), ("46000", "cm"), ("46001", "cu"), ("46015", "")]:
            data = ('{"cell":{"operator":{"plmn":"%s"}}}' % plmn).encode()
            with patch.object(speed.subprocess, "check_output", return_value=data):
                self.assertEqual(speed.operator("1"), expected)
        for carrier, available, expected in [
                ("cm", {"cm": 60, "ct": 10, "cf": 1}, "cm"),
                ("cu", {"cm": 50, "ct": 10, "cf": 1}, "ct"),
                ("ct", {"cf": 1}, "cf"), ("", {"cu": 2, "ct": 9}, "cu")]:
            def fake_probe(state, link, site):
                if site.provider in available:
                    return site, available[site.provider]
            with patch.object(speed, "check"), patch.object(speed, "probe", side_effect=fake_probe):
                site, _ = speed.select_site({"target": "auto"}, (), carrier)
                self.assertEqual(site.provider, expected)

    def test_manual_provider_never_silently_switches(self):
        with patch.object(speed, "check"), patch.object(speed, "probe", return_value=None) as test:
            with self.assertRaisesRegex(speed.TestError, "中国联通"):
                speed.select_site({"target": "cu"}, (), "ct")
            self.assertTrue(test.called)
            self.assertTrue(all(c.args[2].provider == "cu" for c in test.call_args_list))
        with self.assertRaises(speed.TestError):
            speed.rpc("start", {"mode": "quick", "target": "http://127.0.0.1/"})

    def test_local_station_validation_and_public_resolution(self):
        speed.EXTRA_SITES.write_text('[{"provider":"cm","name":"示例移动","host":"test.example.org"}]')
        site = speed.stations()[0]
        answer = (b"Server: dns\nAddress: 8.8.8.8:53\nName: test.example.org\n"
                  b"Address: 198.18.0.1\nAddress: 192.168.1.1\nAddress: 127.0.0.1\n"
                  b"Address: 224.0.0.1\nAddress: 1.1.1.1\n")
        with patch.object(speed.subprocess, "run", return_value=Mock(stdout=answer)):
            self.assertEqual(speed.resolve(site), ("1.1.1.1",))
        with patch.object(speed.subprocess, "run", return_value=Mock(stdout=b"Name: foo\nAddress: 198.18.0.2")):
            self.assertEqual(speed.resolve(site), ())
        speed.EXTRA_SITES.write_text('[{"provider":"cm","name":"bad","host":"a.org/foo"}]')
        with self.assertRaises(speed.TestError):
            speed.stations()

    def test_cloudflare_paths_and_pinned_response(self):
        site = speed.SITES[-1]
        with patch.object(speed.subprocess, "Popen") as popen:
            speed.request("sipa_eth0", site, 0, "random500x500.jpg", 505544)
            args = popen.call_args.args[0]
            self.assertIn("if!sipa_eth0", args)
            self.assertIn("speed.cloudflare.com:443:" + site.ips[0], args)
            self.assertTrue(args[-1].startswith("https://speed.cloudflare.com/__down?bytes=505544&"))
            self.assertNotIn("-k", args)
            speed.request("sipa_eth0", site, 0, "upload.php", 1024, Mock())
            self.assertTrue(popen.call_args.args[0][-1].startswith("https://speed.cloudflare.com/__up?"))
        for sent, accepted in [(64, True), (32, False)]:
            reply = f"|200|0|{sent}|0.05|{site.ips[0]}".encode()
            proc = Mock(stdout=io.BytesIO(reply))
            proc.wait.return_value = 0
            if accepted:
                self.assertEqual(speed.decode(proc, site, 0, "upload", 64), 64)
            else:
                with self.assertRaises(speed.TestError):
                    speed.decode(proc, site, 0, "upload", 64)

    def test_wifi_result_is_scoped_to_ssid_and_band(self):
        link = ("phy0-sta0", "")
        def status(ssid, freq):
            info = f"Connected\n\tSSID: {ssid}\n\tfreq: {freq}.0\n".encode()
            with patch.object(speed.subprocess, "check_output", return_value=info):
                return speed.rpc("status", {})
        with patch.object(speed, "endpoint", return_value=link):
            speed.save({"device":"sipa_eth8", "slot":"1", "phase":"done", "download":9.08})
            curr = status("Example", 2462)
            self.assertEqual(curr["phase"], "idle")
            self.assertNotIn("download", curr)
            self.assertEqual(curr["current"]["band"], "2.4 GHz")
            speed.save(dict(curr, phase="done", download=50))
            self.assertEqual(status("Example", 2462)["download"], 50)
            self.assertNotIn("download", status("Other", 2462))
            self.assertNotIn("download", status("Example", 5200))
            self.assertEqual(status(r"\xe7\xbd\x91", 5200)["current"]["ssid"], "网")
        with patch.object(speed, "endpoint", return_value=("sipa_eth0", "0")):
            self.assertNotIn("download", speed.rpc("status", {}))

    def test_wifi_confirmation_cannot_spend_sim_data(self):
        with patch.object(speed, "endpoint", return_value=("sipa_eth8", "1")), \
                patch.object(speed.subprocess, "Popen") as launch:
            result = speed.rpc("start", {"mode":"standard", "expected":"phy0-sta0:5 GHz:abcd"})
            self.assertEqual(result["phase"], "error")
            self.assertEqual(result["current"]["kind"], "cell")
            launch.assert_not_called()
            with self.assertRaises(speed.TestError):
                speed.check({"id":"active"}, ("phy0-sta0", ""))

    def test_wifi_never_uses_modem_metadata(self):
        link = ("phy0-sta0", "")
        state = dict(id="wifi", mode="quick", current={"kind":"wifi", "ssid":"Example", "band":"5 GHz"})
        with patch.object(speed, "operator", side_effect=AssertionError), \
                patch.object(speed, "band", side_effect=AssertionError), \
                patch.object(speed, "check"), patch.object(speed, "counter", return_value=0), \
                patch.object(speed, "select_site", return_value=(speed.SITES[0],12.2)) as choose, \
                patch.object(speed, "probe_once", return_value=13.1), \
                patch.object(speed, "transfer", return_value=0.3):
            speed.measure(state, link)
            choose.assert_called_once_with(state, link, "")
        self.assertEqual((state["phase"],state["carrier"],state["band"]), ("done","","5 GHz"))
