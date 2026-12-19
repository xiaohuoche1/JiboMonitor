#!/usr/bin/env python3
"""Portable regression checks for the JMRootBridge process contract."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "JiboMonitor" / "JMAudit.m").read_text()


class BridgeProcessContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        start = SOURCE.index("static NSDictionary *jm_run_cmd")
        end = SOURCE.index("+ (nullable NSDictionary *)runJSON", start)
        cls.runner = SOURCE[start:end]
        cls.bridge = SOURCE[end:SOURCE.index("+ (BOOL)killPid", end)]

    def test_poll_wait_is_deadline_bounded(self):
        self.assertIn("CLOCK_MONOTONIC", SOURCE)
        self.assertIn("poll(&pfd, 1, ms)", self.runner)
        self.assertIn("deadline - jm_monotonic_time()", self.runner)
        self.assertNotIn("usleep", self.runner)
        self.assertNotRegex(self.runner, r"while\s*\([^)]*\)\s*\{\s*\}")

    def test_timeout_kills_group_closes_pipe_and_reaps(self):
        self.assertIn("POSIX_SPAWN_SETPGROUP", self.runner)
        self.assertIn("kill(-pid, SIGKILL)", self.runner)
        self.assertIn("kill(pid, SIGKILL)", self.runner)
        self.assertRegex(self.runner, r"waitpid\(pid, &status, 0\)")
        self.assertIn("close(fds[0])", self.runner)
        self.assertIn('@"statusValid": @(statusValid)', self.runner)
        self.assertIn("statusValid && WIFEXITED(status)", self.runner)
        self.assertIn('@"timedOut": @(timedOut)', self.runner)

    def test_output_capture_is_capped(self):
        self.assertIn("maxOutput = 1024 * 1024", self.runner)
        self.assertIn("data.length >= maxOutput", self.runner)

    def test_json_timeout_is_explicit_and_not_retried(self):
        self.assertIn('@"timeout": @YES', self.bridge)
        self.assertIn("助手执行超时", self.bridge)
        self.assertLess(self.bridge.index("if ([r[@\"timedOut\"] boolValue])"),
                        self.bridge.index("BOOL denied = NO"))

    def test_direct_and_sudo_share_one_timeout_budget(self):
        self.assertIn("NSTimeInterval started = jm_monotonic_time()", self.bridge)
        self.assertIn("NSTimeInterval remaining = to - (jm_monotonic_time() - started)", self.bridge)
        self.assertIn("jm_run_cmd(argv, remaining)", self.bridge)

    def test_helper_uses_exec_argument_vector_not_shell(self):
        self.assertIn("posix_spawn(&pid, args[0]", self.runner)
        self.assertNotIn("system(", SOURCE)
        self.assertNotIn("popen(", SOURCE)
        self.assertNotIn("/bin/sh", SOURCE)

    def test_protection_persistence_remains_sync_and_bounded(self):
        self.assertIn("_map.count >= 2048", SOURCE)
        self.assertIn("bundleId.length > 255", SOURCE)
        self.assertIn("[d writeToFile:[self protectFilePath] atomically:YES]", SOURCE)
        self.assertIn("[s writeToFile:dp atomically:YES encoding:NSUTF8StringEncoding error:nil]", SOURCE)

    def test_protection_toggle_is_serial_background_and_callback_returns_main(self):
        self.assertIn("DISPATCH_QUEUE_SERIAL", SOURCE)
        self.assertIn("dispatch_async(daemonQueue", SOURCE)
        self.assertIn("dispatch_async(dispatch_get_main_queue()", SOURCE)
        legacy = re.search(r"- \(void\)setDaemonEnabled:\(BOOL\)on \{\s*\[self setDaemonEnabled:on completion:nil\];\s*\}", SOURCE)
        self.assertIsNotNone(legacy)


if __name__ == "__main__":
    unittest.main()
