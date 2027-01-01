"""RPC tests with synthetic data only. No test changes a real VPN or route."""
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
import json
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[1] / "web/router/f50pro-tailnet"
loader = SourceFileLoader("f50_tailnet", str(SOURCE))
ts = module_from_spec(spec_from_loader(loader.name, loader))
loader.exec_module(ts)

SVC = "/etc/init.d/tailscaled"
PEER = "100.96.1.2"


class TailnetTests(unittest.TestCase):
    def setUp(self):
        self.active = True
        self.enabled = True
        self.exit = ""
        self.commands = []
        self.peer = dict(HostName="example", TailscaleIPs=[PEER], Online=True, Active=False,
                         Relay="test", ExitNodeOption=True, PublicKey="private-field", ID="n1")
        for mock in (patch.object(ts.os, "access", return_value=True),
                     patch.object(ts, "run", side_effect=self.dispatch)):
            mock.start()
            self.addCleanup(mock.stop)

    def dispatch(self, *args, **kwargs):
        self.commands.append(args)
        output = SimpleNamespace(returncode=0, stdout="")
        if args == ("pidof", "tailscaled"):
            output.returncode = int(not self.active)
        elif args[0] == SVC:
            if args[1] == "enabled":
                output.returncode = int(not self.enabled)
            elif args[1] in ("enable", "disable"):
                self.enabled = args[1] == "enable"
            elif args[1] in ("start", "stop"):
                self.active = args[1] == "start"
            else:
                self.fail(args)
        elif args == (ts.CLI, "status", "--json"):
            output.stdout = json.dumps(dict(
                BackendState="Running", Version="1.99.0-test",
                Self=dict(Online=True, DNSName="f50.example.", TailscaleIPs=["fd00::1", "100.96.1.1"]),
                AuthURL="private-field", User={"1": "private-field"}, Peer={"private-field": self.peer},
                ExitNodeStatus={"ID": "n1"} if self.exit else None))
        elif args[0:2] == (ts.CLI, "set"):
            self.assertIn(args[2:], [("--exit-node=" + PEER,), ("--exit-node=",)])
            self.exit = args[2].split("=")[1]
        else:
            self.fail(args)
        return output

    def test_status_redacts_idle_relay_and_private_data(self):
        r = ts.rpc("status", {})
        self.assertEqual(r["ip"], "100.96.1.1")
        self.assertEqual(r["dns"], "f50.example")
        self.assertEqual(r["version"], "1.99.0")
        self.assertNotIn("private-field", json.dumps(r))
        self.assertEqual(r["peers"][0]["route"], "idle")
        self.peer["Active"] = True
        self.assertEqual(ts.peer_info(self.peer)["route"], "derp")
        self.peer["CurAddr"] = "192.0.2.1:12345"
        self.assertEqual(ts.peer_info(self.peer)["route"], "direct")
        self.assertNotIn("192.0.2.1", json.dumps(ts.rpc("status", {})))

    def test_service_and_boot_independent_and_idempotent(self):
        ts.rpc("service", {"enabled": True})
        self.assertNotIn((SVC, "start"), self.commands)
        off = ts.rpc("service", {"enabled": False})
        self.assertTrue(off["autostart"])
        self.assertFalse(off["running"])
        self.assertEqual(off["peers"], [])
        self.assertTrue(ts.rpc("service", {"enabled": True})["online"])
        self.assertFalse(ts.rpc("autostart", {"enabled": False})["autostart"])
        self.assertTrue(self.active)
        self.assertTrue(ts.rpc("autostart", {"enabled": True})["autostart"])
        self.assertEqual(self.commands.count((SVC, "start")), 1)
        self.assertEqual(self.commands.count((SVC, "stop")), 1)
        with patch.object(ts.os, "access", side_effect=lambda name, mode: name.endswith("tailscale")):
            self.assertEqual(ts.service(), "/etc/init.d/tailscale")

    def test_reject_unknown_offline_and_non_exit_peers(self):
        for args in ({}, {"enabled": 1}, {"enabled": "false"}):
            with self.assertRaises(ts.RequestError):
                ts.rpc("service", args)
        for method in ("ping", "exit_node"):
            for ip in ("192.168.1.1", "--exit-node=", "100.96.1.9", None):
                with self.assertRaises(ts.RequestError):
                    ts.rpc(method, {"ip": ip})
            self.peer["Online"] = False
            with self.assertRaises(ts.RequestError):
                ts.rpc(method, {"ip": PEER})
            self.peer["Online"] = True
        self.peer["ExitNodeOption"] = False
        with self.assertRaises(ts.RequestError):
            ts.rpc("exit_node", {"ip": PEER})
        self.assertFalse(any(c[1] in ("set", "ping", "stop") for c in self.commands))

    def test_exit_only_updates_requested_preference_and_can_clear_offline(self):
        self.assertEqual(ts.rpc("exit_node", {"ip": PEER})["exit_ip"], PEER)
        self.peer["Online"] = False
        self.assertEqual(ts.rpc("exit_node", {"ip": ""})["exit_ip"], "")
        self.assertEqual([c for c in self.commands if c[1] == "set"], [
            (ts.CLI, "set", "--exit-node=" + PEER), (ts.CLI, "set", "--exit-node=")])

    def test_ping_direct_after_derp_and_nonzero_relay_only(self):
        relay = "pong from test (100.96.1.2) via DERP(test) in 49.5ms\n"
        for text, route, ms in [(relay + "direct connection not established\n", "derp", 49.5),
                                (relay + "pong from test via 192.0.2.1:41641 in 850µs", "direct", .85),
                                ("pong from test via [fd00::1]:41641 in 1.5s", "direct", 1500)]:
            with patch.object(ts, "run", return_value=SimpleNamespace(stdout=text, returncode=1)):
                self.assertEqual(ts.ping(PEER), {"ip": PEER, "route": route, "ms": ms})
        with patch.object(ts, "run", return_value=SimpleNamespace(stdout="timeout", returncode=1)):
            with self.assertRaises(ts.RequestError):
                ts.ping(PEER)

    def test_acl(self):
        obj = SOURCE.name
        acl = json.loads(SOURCE.with_suffix(".json").read_text())[obj]
        self.assertEqual(acl["read"]["ubus"][obj], ["status"])
        self.assertEqual(set(acl["write"]["ubus"][obj]), set(ts.METHODS) - {"status"})


if __name__ == "__main__":
    unittest.main()
