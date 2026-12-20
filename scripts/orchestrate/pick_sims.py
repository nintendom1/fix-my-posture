#!/usr/bin/env python3
"""Pick the two simulators validate-fast.sh runs its halves on: the same device type and runtime, so both halves see
the same screen and safe areas.

    pick_sims.py [--sim <udid|name>] [--second-name NAME]    prints: A_UDID B_UDID A_STATE B_STATE
"""
import argparse
import json
import subprocess
import sys

RUNTIME_PREFIX = "com.apple.CoreSimulator.SimRuntime.iOS-"


def is_phone(device: dict) -> bool:
    """An ordinary iPhone, judged by its device type and never by its display name; foldables are left out."""
    device_type = device.get("deviceTypeIdentifier", "")
    return "SimDeviceType.iPhone" in device_type and "Duo" not in device_type and "Duo" not in device.get("name", "")


def pick(inventory: dict, wanted: str, second_name: str, create) -> tuple[str, str, str, str]:
    """Returns (A udid, B udid, A state, B state). `create(name, device_type, runtime)` makes a device, returns its udid."""
    candidates = []
    for runtime, devices in inventory.items():
        if not runtime.startswith(RUNTIME_PREFIX):
            continue
        version = tuple(int(part) for part in runtime.split("iOS-")[1].split("-"))
        if version < (17,):
            continue
        for device in devices:
            if not device.get("isAvailable") or not is_phone(device) or device["name"] == second_name:
                continue
            if wanted and wanted not in (device["udid"], device["name"]):
                continue
            device_type = device["deviceTypeIdentifier"]
            candidates.append((device_type.endswith("iPhone-15-Pro"), version, device["name"], device["udid"], runtime,
                               device_type, device.get("state", "Shutdown")))
    if not candidates:
        raise SystemExit("No available iPhone simulator with iOS 17+.")
    _, _, _, udid, runtime, device_type, state = max(candidates)
    # Reuse the cached second device only when it is the same model on the same runtime.
    second = [d for d in inventory.get(runtime, [])
              if d["name"] == second_name and d.get("isAvailable") and d.get("deviceTypeIdentifier") == device_type]
    if second:
        return udid, second[0]["udid"], state, second[0].get("state", "Shutdown")
    return udid, create(second_name, device_type, runtime), state, "Shutdown"


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--sim", default="")
    parser.add_argument("--second-name", default="FMP 15 Pro B")
    args = parser.parse_args(argv)
    inventory = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))["devices"]

    def create(name: str, device_type: str, runtime: str) -> str:
        return subprocess.check_output(["xcrun", "simctl", "create", name, device_type, runtime], text=True).strip()

    print(*pick(inventory, args.sim, args.second_name, create))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
