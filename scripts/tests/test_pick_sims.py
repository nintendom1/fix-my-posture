"""Tests for the simulator picker (scripts/orchestrate/pick_sims.py), on a mock inventory; no simulator is touched."""

from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("pick_sims", REPO_ROOT / "scripts/orchestrate/pick_sims.py")
picker = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(picker)

RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-18-2"
PRO = "com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro"
SE = "com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation"
DUO = "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo"
IPAD = "com.apple.CoreSimulator.SimDeviceType.iPad-Pro-11-inch"


def device(name: str, udid: str, device_type: str, state: str = "Shutdown") -> dict:
    return {"name": name, "udid": udid, "deviceTypeIdentifier": device_type, "isAvailable": True, "state": state}


class Creator:
    def __init__(self) -> None:
        self.calls: list[tuple[str, str, str]] = []

    def __call__(self, name: str, device_type: str, runtime: str) -> str:
        self.calls.append((name, device_type, runtime))
        return "NEW"


class PickTests(unittest.TestCase):
    def test_a_renamed_simulator_is_accepted_by_its_uuid(self) -> None:
        inventory = {RUNTIME: [device("FMP Review A", "AAA", PRO), device("iPhone 15 Pro", "BBB", PRO)]}
        a, _, _, _ = picker.pick(inventory, "AAA", "FMP 15 Pro B", Creator())
        self.assertEqual(a, "AAA")

    def test_an_iphone_renamed_duo_is_accepted_by_its_uuid(self) -> None:
        inventory = {RUNTIME: [device("Duo Review A", "AAA", PRO), device("iPhone SE", "SE1", SE)]}
        self.assertEqual(picker.pick(inventory, "AAA", "FMP 15 Pro B", Creator())[0], "AAA")
        self.assertEqual(picker.pick(inventory, "Duo Review A", "FMP 15 Pro B", Creator())[0], "AAA")

    def test_a_real_duo_renamed_to_a_plain_name_is_still_excluded(self) -> None:
        inventory = {RUNTIME: [device("Review A", "D", DUO)]}
        with self.assertRaises(SystemExit):
            picker.pick(inventory, "D", "FMP 15 Pro B", Creator())

    def test_a_renamed_simulator_is_accepted_by_its_name(self) -> None:
        inventory = {RUNTIME: [device("FMP Review A", "AAA", PRO)]}
        a, _, _, _ = picker.pick(inventory, "FMP Review A", "FMP 15 Pro B", Creator())
        self.assertEqual(a, "AAA")

    def test_family_is_judged_by_device_type_not_name(self) -> None:
        inventory = {RUNTIME: [device("iPhone Lookalike", "PAD", IPAD), device("iPad", "PH", PRO)]}
        a, _, _, _ = picker.pick(inventory, "", "FMP 15 Pro B", Creator())
        self.assertEqual(a, "PH")

    def test_the_duo_and_ipads_are_never_picked(self) -> None:
        inventory = {RUNTIME: [device("FMP Duo", "D", DUO), device("iPad", "P", IPAD)]}
        with self.assertRaises(SystemExit):
            picker.pick(inventory, "", "FMP 15 Pro B", Creator())
        with self.assertRaises(SystemExit):
            picker.pick(inventory, "D", "FMP 15 Pro B", Creator())

    def test_default_prefers_the_15_pro(self) -> None:
        inventory = {RUNTIME: [device("iPhone SE", "SE1", SE), device("iPhone 15 Pro", "PRO1", PRO)]}
        a, _, _, _ = picker.pick(inventory, "", "FMP 15 Pro B", Creator())
        self.assertEqual(a, "PRO1")

    def test_the_cached_second_is_reused_for_the_same_model(self) -> None:
        inventory = {RUNTIME: [device("iPhone 15 Pro", "A", PRO), device("FMP 15 Pro B", "B", PRO, "Booted")]}
        creator = Creator()
        self.assertEqual(picker.pick(inventory, "", "FMP 15 Pro B", creator), ("A", "B", "Shutdown", "Booted"))
        self.assertEqual(creator.calls, [])

    def test_a_cached_second_of_another_model_is_not_reused(self) -> None:
        inventory = {RUNTIME: [device("iPhone SE", "SE1", SE), device("FMP 15 Pro B", "OLD", PRO)]}
        creator = Creator()
        a, b, _, state_b = picker.pick(inventory, "SE1", "FMP 15 Pro B", creator)
        self.assertEqual((a, b, state_b), ("SE1", "NEW", "Shutdown"))
        self.assertEqual(creator.calls, [("FMP 15 Pro B", SE, RUNTIME)])

    def test_a_cached_second_on_another_runtime_is_not_reused(self) -> None:
        other = "com.apple.CoreSimulator.SimRuntime.iOS-17-5"
        inventory = {RUNTIME: [device("iPhone 15 Pro", "A", PRO)], other: [device("FMP 15 Pro B", "OLD", PRO)]}
        creator = Creator()
        _, b, _, _ = picker.pick(inventory, "", "FMP 15 Pro B", creator)
        self.assertEqual(b, "NEW")
        self.assertEqual(creator.calls, [("FMP 15 Pro B", PRO, RUNTIME)])

    def test_the_state_of_the_first_is_reported(self) -> None:
        inventory = {RUNTIME: [device("iPhone 15 Pro", "A", PRO, "Booted")]}
        self.assertEqual(picker.pick(inventory, "", "FMP 15 Pro B", Creator())[2], "Booted")


if __name__ == "__main__":
    unittest.main()
