.PHONY: swift-build swift-run python-install python-run python-test health-check

# Swift
swift-build:
	cd swift && swift build

swift-run: swift-build
	cd swift && swift run

# Python
python-install:
	cd python && pip install -e ".[dev]"

python-run:
	cd python && python -m agentpilot "$(GOAL)"

python-test:
	cd python && python -m pytest tests/ -v

# Health check
health-check:
	@curl -s -H "Authorization: Bearer $(TOKEN)" http://127.0.0.1:8420/health | python3 -m json.tool
