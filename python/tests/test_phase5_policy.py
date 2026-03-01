"""Tests for Phase 5 policy engine additions."""

from __future__ import annotations

import pytest

from agentpilot.agent.policy import PolicyEngine, PolicyViolation


def test_shell_sudo_blocked():
    policy = PolicyEngine()
    with pytest.raises(PolicyViolation, match="blocked pattern"):
        policy.validate("run_shell", {"command": "sudo rm -rf /"})


def test_shell_safe_command_allowed():
    policy = PolicyEngine()
    policy.validate("run_shell", {"command": "echo hello"})  # should not raise


def test_shell_mkfs_blocked():
    policy = PolicyEngine()
    with pytest.raises(PolicyViolation, match="blocked pattern"):
        policy.validate("run_shell", {"command": "mkfs.ext4 /dev/sda1"})


def test_file_read_system_blocked():
    policy = PolicyEngine()
    with pytest.raises(PolicyViolation, match="restricted directory"):
        policy.validate("file_read", {"path": "/System/Library/foo.txt"})


def test_file_read_tmp_allowed():
    policy = PolicyEngine()
    policy.validate("file_read", {"path": "/tmp/test.txt"})  # should not raise


def test_file_write_usr_blocked():
    policy = PolicyEngine()
    with pytest.raises(PolicyViolation, match="restricted directory"):
        policy.validate("file_write", {"path": "/usr/local/bin/evil", "content": "x"})


def test_file_write_home_allowed():
    policy = PolicyEngine()
    policy.validate("file_write", {"path": "/Users/test/file.txt", "content": "x"})  # should not raise
