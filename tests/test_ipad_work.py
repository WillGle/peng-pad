#!/usr/bin/env python3
"""Tests for the ipad-work PIN lock and power daemon.

No third-party test runner: run `python3 tests/test_ipad_work.py`.
The property tests use a deterministic generator and many cases, so they run
on the host without GTK, Wayland or an iPad.
"""
import importlib.machinery
import importlib.util
import os
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DISTRO = ROOT / "ipad-config" / "minimal-desktop" / "distro"


def load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, str(path))
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


lock = load("ipad_work_lock", DISTRO / "ipad-work-lock")
powerd = load("ipad_work_powerd", DISTRO / "ipad-work-powerd")
powerd.log = lambda *args, **kwargs: None

GOLDEN_SALT = bytes.fromhex("00112233445566778899aabbccddeeff")
GOLDEN_PIN = "474601"
GOLDEN_HASH = (
    "pbkdf2-sha256$200000$00112233445566778899aabbccddeeff$"
    "1599f893fd439975829a1577238b57161705a8c8e3b1bd71833a5714e9b4dcc4"
)


def test_pin_golden():
    assert lock.make_hash(GOLDEN_PIN, GOLDEN_SALT) == GOLDEN_HASH
    assert lock.verify_hash(GOLDEN_PIN, GOLDEN_HASH) == (True, "ok")
    assert lock.verify_hash("000000", GOLDEN_HASH) == (False, "wrong PIN")


def test_pin_hash_property():
    rng = random.Random(0x1AD)
    for _ in range(300):
        pin = "".join(rng.choice("0123456789") for _ in range(6))
        salt = bytes(rng.randrange(256) for _ in range(16))
        line = lock.make_hash(pin, salt)
        ok, why = lock.verify_hash(pin, line)
        assert ok and why == "ok", (pin, line)
        wrong = "000000" if pin != "000000" else "111111"
        ok, why = lock.verify_hash(wrong, line)
        assert not ok and why == "wrong PIN", (pin, wrong)
        assert lock.make_hash(pin, salt) == line


def test_pin_malformed_property():
    rng = random.Random(0xBAD)
    for _ in range(500):
        line = "".join(rng.choice("0123456789abcdef$xyz") for _ in range(rng.randrange(0, 80)))
        ok, _why = lock.verify_hash("123456", line)
        assert not ok


def test_retry_delay_bounds_property():
    rng = random.Random(0x5EED)
    for _ in range(1000):
        attempt = rng.randrange(0, 12)
        base = rng.uniform(0.01, 1.0)
        cap = rng.uniform(0.1, 10.0)
        jitter = rng.uniform(0.0, 0.5)
        delay = powerd.retry_delay(attempt, base, cap, jitter, rng)
        assert 0.0 <= delay <= cap, (attempt, base, cap, jitter, delay)
        if jitter == 0.0:
            assert abs(delay - min(cap, base * (2 ** attempt))) < 1e-12


def test_retry_call_property():
    rng = random.Random(0xC0FFEE)
    for _ in range(300):
        attempts = rng.randrange(1, 6)
        failures = rng.randrange(0, attempts + 2)
        calls = []
        sleeps = []

        def work():
            calls.append(1)
            return len(calls) > failures

        ok = powerd.retry_call(work, attempts=attempts, base=0.1, cap=1.0,
                               jitter=0.2, sleep=sleeps.append,
                               rng=random.Random(rng.randrange(1 << 30)))
        expected_ok = failures < attempts
        assert ok == expected_ok, (attempts, failures, ok)
        assert len(calls) == min(failures + 1, attempts)
        assert len(sleeps) == max(0, min(failures, attempts - 1))
        assert all(0.0 <= delay <= 1.0 for delay in sleeps)


def test_spawn_retry_property():
    rng = random.Random(0x5A17)
    original = powerd.subprocess.Popen
    try:
        for _ in range(100):
            failures = rng.randrange(0, 4)
            attempts = rng.randrange(1, 6)
            calls = []
            sleeps = []

            def fake_popen(*_args, **_kwargs):
                calls.append(1)
                if len(calls) <= failures:
                    raise OSError("not ready")
                return object()

            powerd.subprocess.Popen = fake_popen
            ok = powerd.spawn_retry(["x"], attempts=attempts,
                                    rng=random.Random(rng.randrange(1 << 30)),
                                    sleep=sleeps.append)
            assert ok == (failures < attempts), (attempts, failures, ok)
            assert len(calls) == min(failures + 1, attempts)
            assert len(sleeps) == max(0, min(failures, attempts - 1))
    finally:
        powerd.subprocess.Popen = original


def test_power_event_golden():
    daemon = powerd.Daemon(dry_run=True)
    actions = []
    daemon.lock = lambda: actions.append("lock")
    daemon.poweroff = lambda: actions.append("poweroff")
    daemon.toggle_mute = lambda: actions.append("toggle-mute")
    daemon.set_mute = lambda muted: actions.append(f"mute:{int(muted)}")
    daemon.volume = lambda delta: actions.append(f"volume:{delta}")

    device = powerd.Device("/dev/null", -1, "gpio-keys", b"", True)
    daemon.devices[device.path] = device
    daemon.handle(device, powerd.EV_KEY, powerd.KEY_POWER, 1, 10.0)
    daemon.handle(device, powerd.EV_KEY, powerd.KEY_POWER, 0, 10.5)
    daemon.handle(device, powerd.EV_KEY, powerd.KEY_POWER, 1, 20.0)
    daemon.handle(device, powerd.EV_KEY, powerd.KEY_POWER, 0, 22.1)
    daemon.handle(device, powerd.EV_KEY, powerd.KEY_VOLUMEUP, 1, 30.0)
    daemon.handle(device, powerd.EV_KEY, powerd.KEY_VOLUMEDOWN, 1, 31.0)
    daemon.handle(device, powerd.EV_KEY, powerd.KEY_MUTE, 1, 40.0)
    daemon.handle(device, powerd.EV_KEY, powerd.KEY_MUTE, 0, 40.1)

    original = powerd.key_down
    try:
        powerd.key_down = lambda _fd, _code: True
        daemon.settle_mute(41.0)
    finally:
        powerd.key_down = original

    keyboard = powerd.Device("/dev/null", -1, "USB Keyboard", b"", False)
    daemon.devices[keyboard.path] = keyboard
    daemon.handle(keyboard, powerd.EV_KEY, powerd.KEY_MUTE, 1, 50.0)

    assert actions == [
        "lock",
        "poweroff",
        "volume:+",
        "volume:-",
        "mute:1",
        "toggle-mute",
    ], actions


def main():
    tests = [(name, value) for name, value in sorted(globals().items())
             if name.startswith("test_") and callable(value)]
    failed = 0
    for name, test in tests:
        try:
            test()
        except Exception as error:
            failed += 1
            print(f"FAIL {name}: {error!r}")
        else:
            print(f"PASS {name}")
    print(f"{len(tests) - failed}/{len(tests)} tests passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
