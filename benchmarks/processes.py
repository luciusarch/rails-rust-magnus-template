"""Single wait4 reaper, bounded nonblocking pipes and Linux process-group cleanup."""

import os
import selectors
import signal
import subprocess
import time

CAPTURE_BYTES = 256 * 1024


def launch(argv, env, timeout, observe=None):
    start = time.monotonic_ns()
    deadline = start + int(timeout * 1e9)
    child = subprocess.Popen(argv, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             start_new_session=True)
    captured = {"stdout": bytearray(), "stderr": bytearray()}
    truncated = False
    termination = []
    pid = 0
    with selectors.DefaultSelector() as selector:
        for name in captured:
            stream = getattr(child, name)
            os.set_blocking(stream.fileno(), False)
            selector.register(stream, selectors.EVENT_READ, name)

        def drain(wait):
            nonlocal truncated
            for event, _ in selector.select(wait):
                try:
                    chunk = os.read(event.fd, 65536)
                except BlockingIOError:
                    continue
                if not chunk:
                    selector.unregister(event.fileobj)
                    continue
                buffer = captured[event.data]
                remaining = CAPTURE_BYTES - len(buffer)
                buffer.extend(chunk[:remaining])
                truncated |= len(chunk) > remaining

        def terminate(sig):
            termination.append(sig.name)
            try:
                os.killpg(child.pid, sig)
            except ProcessLookupError:
                pass

        try:
            while True:
                pid, status, accounting = os.wait4(child.pid, os.WNOHANG)
                finish = time.monotonic_ns()
                if pid:
                    break
                if observe is not None:
                    observe(child.pid, finish - start)
                if finish >= deadline:
                    if not termination:
                        terminate(signal.SIGTERM)
                        deadline = finish + 100_000_000
                    elif len(termination) == 1:
                        terminate(signal.SIGKILL)
                drain(0.001)
            while selector.get_map():
                # A worker never starts grandchildren. Don't wait on inherited
                # pipes if an invalid worker did so anyway.
                previous = sum(map(len, captured.values()))
                drain(0)
                if truncated or sum(map(len, captured.values())) == previous:
                    break
        finally:
            if child.returncode is None:
                if not pid:
                    terminate(signal.SIGKILL)
                    _, status, _ = os.wait4(child.pid, 0)
                child.returncode = os.waitstatus_to_exitcode(status)
            child.stdout.close()
            child.stderr.close()

    return {
        "pid": child.pid, "process_group_id": child.pid, "process_wall_ns": finish - start,
        "exit_code": child.returncode if child.returncode >= 0 else None,
        "signal": -child.returncode if child.returncode < 0 else None, "termination": termination,
        "peak_rss_bytes": accounting.ru_maxrss * 1024,
        "user_cpu_ns": round(accounting.ru_utime * 1e9),
        "system_cpu_ns": round(accounting.ru_stime * 1e9),
        "stderr": captured["stderr"].decode(errors="replace"), "output_truncated": truncated,
        "stdout": captured["stdout"].decode(errors="replace"),
    }
