import copy
import hashlib
import json
import os
import signal
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import builds
import datasets
import metrics
import plan
import reporting
import validation
from processes import launch
from python import pure_python
from runner import parser, worker_record


class DatasetTests(unittest.TestCase):
    def test_fixed_seed_bytes_and_counts(self):
        expected = bytes.fromhex("ffffffffffffffff00000000000000000100000000000000")
        self.assertEqual(b"".join(struct.pack("<q", n) for n in datasets.values(424242, 3)), expected)
        self.assertEqual(list(datasets.decode(expected, 3)), [-1, 0, 1])
        self.assertEqual(list(datasets.values(0, 4)), [-1, 0, 1, -777])
        for size in (100, 1000, 10000, 100000, 1000000):
            self.assertEqual(sum(1 for _ in datasets.values(424242, size)), size)
        self.assertNotEqual(list(datasets.values(1, 20)), list(datasets.values(2, 20)))

    def test_digest_oracle_and_truncation(self):
        with tempfile.TemporaryDirectory() as directory:
            for name, (values, expected) in datasets.EDGES.items():
                path, meta = datasets.fixture(directory, None, len(values), name)
                datasets.verify(path, meta)
                self.assertEqual(meta["reference_result"], expected)
                self.assertEqual(meta["sha256"], hashlib.sha256(path.read_bytes()).hexdigest())
                data = path.read_bytes()
                for bad in (data + b"\x00", data[:-1]) if data else (b"\x00",):
                    path.write_bytes(bad)
                    with self.assertRaisesRegex(ValueError, "length"):
                        datasets.verify(path, meta)
                if data:
                    path.write_bytes(bytes([data[0] ^ 1]) + data[1:])
                    with self.assertRaisesRegex(ValueError, "digest"):
                        datasets.verify(path, meta)

    def test_python_precedence_and_immutability(self):
        for invalid in (True, None, 1.0, "2"):
            with self.assertRaises(TypeError):
                pure_python.api([3037000500, invalid])
        with self.assertRaisesRegex(OverflowError, "input outside"):
            pure_python.api([3037000500, -(2**63) - 1])
        for values, expected in datasets.EDGES.values():
            original = values.copy()
            if expected.isdecimal():
                self.assertEqual(str(pure_python.api(values)), expected)
            else:
                with self.assertRaisesRegex(OverflowError, expected):
                    pure_python.api(values)
            self.assertEqual(values, original)


class MeasurementTests(unittest.TestCase):
    def test_exact_standard_plan_without_running_it(self):
        limits, cells = plan.matrix("standard")
        jobs = list(plan.schedule(limits, cells, 424242))
        self.assertEqual((len(cells), len(jobs), sum(calls for _, _, discard, _, calls in jobs if not discard)),
                         (78, 394, 5220))
        self.assertEqual(sum(row[2] for row in jobs), 25)
        self.assertEqual(jobs, list(plan.schedule(limits, cells, 424242)))
        self.assertNotEqual(jobs, list(plan.schedule(limits, cells, 424243)))

    def test_statistics_and_group_wall(self):
        stats = metrics.statistics_for([10, 20, 30, 40], 50, 10)
        self.assertEqual((stats["median_ns"], stats["p95_ns"], stats["mean_ns"]), (25, 38.5, 25))
        self.assertEqual((stats["min_ns"], stats["max_ns"]), (10, 40))
        self.assertAlmostEqual(stats["sd_ns"], 12.909944487)
        self.assertAlmostEqual(stats["cv"], 12.909944487 / 25)
        self.assertEqual(stats["ops_per_second"], 80_000_000)
        self.assertEqual(stats["elements_per_second"], 800_000_000)
        self.assertIsNone(metrics.statistics_for([], 0, 2))
        self.assertIsNone(metrics.statistics_for([0], 0, 2)["sd_ns"])
        self.assertIsNone(metrics.statistics_for([0], 0, 2)["ops_per_second"])
        for invalid in (-1, float("nan"), float("inf"), True):
            with self.assertRaises(ValueError):
                metrics.statistics_for([invalid], 1, 1)

    def test_timeout_reaps_and_captures_bounded_stderr(self):
        code = "import signal,sys,time; signal.signal(signal.SIGTERM,signal.SIG_IGN); print('ready',file=sys.stderr,flush=True); time.sleep(5)"
        result = launch([sys.executable, "-c", code], os.environ.copy(), .5)
        self.assertEqual(result["termination"], ["SIGTERM", "SIGKILL"])
        self.assertEqual(result["signal"], signal.SIGKILL)
        self.assertIn("ready", result["stderr"])
        self.assertIsNone(result["exit_code"])
        with self.assertRaises(ChildProcessError):
            os.waitpid(result["pid"], os.WNOHANG)
        loud = launch([sys.executable, "-c", "print('x' * 400000)"], os.environ.copy(), 3)
        self.assertTrue(loud["output_truncated"])
        self.assertLessEqual(len(loud["stdout"]), 262144)
        self.assertGreater(result["peak_rss_bytes"], 0)
        self.assertEqual(result["peak_rss_bytes"] % 1024, 0)
        self.assertGreater(result["user_cpu_ns"] + result["system_cpu_ns"], 0)

    def test_invalid_cli(self):
        with open(os.devnull, "w") as discard:
            for args in (["--profile", "extended"], ["--profile", "smoke", "--seed", "-1"]):
                call = subprocess.run([sys.executable, "benchmarks/runner.py", "run", *args, "--output-dir", "tmp/fail"],
                                      stderr=discard, check=False)
                self.assertNotEqual(call.returncode, 0)
        self.assertEqual(parser().parse_args(["run", "--profile", "smoke", "--output-dir", "tmp/ok"]).profile, "smoke")


class IntegrationTests(unittest.TestCase):
    def setUp(self):
        self.control = Path("tmp/rr003/control").resolve()
        self.manifest = builds.checked(self.control)

    def test_all_adapters_decode_and_match_oracle(self):
        modes = [item[0] for item in plan.PRINCIPAL] + ["gvl_held", "gvl_released"]
        with tempfile.TemporaryDirectory() as directory:
            for size, edge in [(0, "empty"), (3, "zeros"), (4, "known"), (3, "signed"), (1, "boundary"), (1000000, None)]:
                path, metadata = datasets.fixture(directory, 424242, size, edge)
                datasets.verify(path, metadata)
                for mode in modes:
                    with self.subTest(size=size, edge=edge, implementation=mode):
                        cell = plan.configuration(mode, "kernel", size, 1, 1)
                        identity, argv = builds.worker(self.control, cell, path, metadata["reference_result"], 0, 1)
                        launched = launch(argv, {**os.environ, "RAYON_NUM_THREADS": "1"}, 10)
                        self.assertEqual(launched["exit_code"], 0, launched["stderr"])
                        payload = json.loads(launched["stdout"])
                        self.assertEqual(payload["result"], metadata["reference_result"])
                        if identity in {"production", "control"}:
                            self.assertEqual(payload["binary_sha256"], self.manifest["artifacts"][identity]["sha256"])

    def test_actual_rayon_worker_counts(self):
        with tempfile.TemporaryDirectory() as directory:
            path, metadata = datasets.fixture(directory, 424242, 100)
            for threads in (1, 2, 4, 8):
                cell = plan.configuration("rust_rayon", "kernel", 100, threads, 1)
                row = worker_record(cell, metadata, path, self.control, self.manifest, 0, False, 2, 5, 8, threads)
                self.assertEqual((row["status"], row["effective_threads"]), ("success", threads))

    def test_matched_caller_totals_outside_campaign(self):
        with tempfile.TemporaryDirectory() as directory:
            path, metadata = datasets.fixture(directory, 424242, 100)
            for callers in (1, 2, 4, 8):
                pair = []
                for mode in ("gvl_held", "gvl_released"):
                    cell = plan.configuration(mode, "concurrent", 100, 2, callers)
                    row = worker_record(cell, metadata, path, self.control, self.manifest, 0, False, 2, 8, 8, callers)
                    self.assertEqual((row["status"], row["successful_ops"], row["effective_threads"]), ("success", 8, 2))
                    self.assertEqual(len(row["warmup_ns"]), 2 * callers)
                    self.assertGreaterEqual(row["group_wall_ns"], max(row["samples_ns"]))
                    self.assertAlmostEqual(row["statistics"]["ops_per_second"], 8e9 / row["group_wall_ns"])
                    pair.append(row)
                for name in ("build_sha256", "binary_sha256", "result", "new_thread_names"):
                    self.assertEqual(pair[0][name], pair[1][name])

    def test_strict_native_and_ruby_semantics(self):
        worker = Path("benchmarks/tests/ruby_semantics.rb")
        for mode, library in (("ffi", builds.PRODUCTION), ("gvl_held", self.control / "rust_core.so"),
                              ("gvl_released", self.control / "rust_core.so"), ("ruby_api", "-")):
            with self.subTest(mode=mode):
                subprocess.run(["ruby", str(worker), mode, str(library)],
                               env={**os.environ, "RAYON_NUM_THREADS": "2"}, check=True)
        self.assertNotEqual(self.manifest["artifacts"]["production"]["sha256"], self.manifest["artifacts"]["control"]["sha256"])

    def test_rust_overflow_classes(self):
        with tempfile.TemporaryDirectory() as directory:
            for name in ("multiplication", "accumulation"):
                path, metadata = datasets.fixture(directory, None, len(datasets.EDGES[name][0]), name)
                for mode in ("rust_serial", "rust_rayon"):
                    cell = plan.configuration(mode, "kernel", metadata["size"], 1, 1)
                    _, argv = builds.worker(self.control, cell, path, "0", 0, 1)
                    result = launch(argv, {**os.environ, "RAYON_NUM_THREADS": "1"}, 5)
                    self.assertNotEqual(result["exit_code"], 0)
                    self.assertIn(name.capitalize() + "Overflow", result["stderr"])

    def test_wrong_oracle_and_fixture_length_fail(self):
        with tempfile.TemporaryDirectory() as directory:
            path, metadata = datasets.fixture(directory, 424242, 100)
            cell = plan.configuration("python_api", "api", 100, 1, 1)
            wrong = {**metadata, "reference_result": "0"}
            row = worker_record(cell, wrong, path, self.control, self.manifest, 0, False, 2, 5, 5, 1)
            self.assertEqual((row["status"], row["statistics"], row["successful_ops"]), ("error", None, 0))
            path.write_bytes(path.read_bytes()[:-1])
            for mode in ("python_api", "ruby_api", "rust_serial", "rust_rayon", "ffi"):
                cell = plan.configuration(mode, "kernel", 100, 1, 1)
                row = worker_record(cell, metadata, path, self.control, self.manifest, 0, False, 2, 5, 5, 1)
                self.assertEqual(row["status"], "error")
                self.assertIn("fixture length mismatch", row["stderr"])


@unittest.skipUnless(os.environ.get("RR003_TEST_RESULTS"), "post-campaign validation")
class ResultTests(unittest.TestCase):
    def test_schema_negatives_and_reproducible_reports(self):
        path = Path(os.environ["RR003_TEST_RESULTS"])
        document = validation.load_json(path)
        validation.validate(document, fixture_dir=path.parent / "fixtures")
        for mutate in (
            lambda data: data["records"].pop(),
            lambda data: data["records"][1].update(process_id=data["records"][0]["process_id"]),
            lambda data: data["records"][0].update(user_cpu_ns=-1),
            lambda data: data["records"][0].update(measurement_scope="cold"),
            lambda data: data["records"][0].update(result="9223372036854775808"),
            lambda data: data["datasets"][0].update(sha256="0" * 64),
            lambda data: data["environment"]["resources"].update(rss_input_unit="MB"),
            lambda data: data["summaries"].clear(),
        ):
            altered = copy.deepcopy(document)
            mutate(altered)
            with self.assertRaises(ValueError):
                validation.validate(altered)
        with tempfile.TemporaryDirectory() as directory:
            reporting.render(document, directory)
            for file in Path(directory).iterdir():
                self.assertEqual(file.read_bytes(), (path.parent / file.name).read_bytes())
        reporting.assert_csv(document, path.parent / "benchmark-summary.csv")
        pts = reporting.points(document)
        stats = {(row["implementation"], row["measurement_scope"], row["size"], row["requested_threads"], row["concurrent_callers"]):
                 row["statistics"] for row in document["summaries"]}
        baseline = stats["rust_rayon", "kernel", 10000, 1, 1]["median_ns"]
        faster = stats["rust_rayon", "kernel", 10000, 2, 1]["median_ns"]
        speedup = next(point[3] for point in pts["rayon-speedup"] if "workers 2" in point[1])
        efficiency = next(point[3] for point in pts["rayon-efficiency"] if "workers 2" in point[1])
        self.assertEqual(speedup, baseline / faster)
        self.assertEqual(efficiency, speedup / 2)
        self.assertEqual(json.loads(json.dumps({"result": "9223372030926249001"}))["result"], "9223372030926249001")
