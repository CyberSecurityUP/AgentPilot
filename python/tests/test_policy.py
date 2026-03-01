"""Tests for the policy engine."""

from __future__ import annotations

import pytest

from agentpilot.agent.policy import PolicyEngine, PolicyViolation


def test_text_length_limit():
    policy = PolicyEngine()
    with pytest.raises(PolicyViolation, match="Text too long"):
        policy.validate("type_text", {"text": "x" * 501})


def test_text_under_limit():
    policy = PolicyEngine()
    policy.validate("type_text", {"text": "hello world"})  # should not raise


def test_blocked_credit_card():
    policy = PolicyEngine()
    with pytest.raises(PolicyViolation, match="blocked pattern"):
        policy.validate("type_text", {"text": "My card is 4111-1111-1111-1111"})


def test_app_allowlist():
    policy = PolicyEngine(app_allowlist=["Safari", "Terminal"])
    policy.validate("open_app", {"app_name": "Safari"})  # OK
    with pytest.raises(PolicyViolation, match="not in the allowlist"):
        policy.validate("open_app", {"app_name": "System Preferences"})


def test_destructive_click_detection():
    policy = PolicyEngine()
    assert policy.check_destructive_click("1234/AXWindow[0]/AXButton[Delete]")
    assert policy.check_destructive_click("1234/AXButton[Send Message]")
    assert not policy.check_destructive_click("1234/AXButton[Open]")
