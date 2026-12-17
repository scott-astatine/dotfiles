#!/usr/bin/env python3
"""Lightweight real-time PipeWire default-source RMS & dB sampler for sidebar mic telemetry."""
import math
import signal
import struct
import subprocess
import sys

_proc = None


def _cleanup(_signum=None, _frame=None):
    global _proc
    if _proc is not None and _proc.poll() is None:
        try:
            _proc.terminate()
            _proc.wait(timeout=0.3)
        except Exception:
            try:
                _proc.kill()
            except Exception:
                pass
    sys.exit(0)


signal.signal(signal.SIGTERM, _cleanup)
signal.signal(signal.SIGINT, _cleanup)


def main():
    global _proc
    cmd = [
        "parec",
        "--device=@DEFAULT_SOURCE@",
        "--format=s16le",
        "--rate=16000",
        "--channels=1",
        "--latency-msec=40",
    ]
    _proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    chunk_bytes = 800 * 2  # ~50ms chunks (~20 Hz)
    try:
        while True:
            data = _proc.stdout.read(chunk_bytes)
            if not data or len(data) < 2:
                break
            n = len(data) // 2
            samples = struct.unpack(f"<{n}h", data[: n * 2])
            rms = math.sqrt(sum(s * s for s in samples) / n) / 32768.0
            db = max(-60.0, 20.0 * math.log10(max(1e-4, rms)))
            level = max(0.0, min(1.0, (db + 56.0) / 50.0))
            sys.stdout.write(f"{level:.3f} {int(round(db))}\n")
            sys.stdout.flush()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
    finally:
        _cleanup()


if __name__ == "__main__":
    main()
