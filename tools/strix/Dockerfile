# syntax=docker/dockerfile:1

### This file was generated with Claude, to enable to run Strix inside a single Docker container.
### Othrwise, would not be possible to put limits (eg CPU/memory) from run-tools.py

# Strix (https://github.com/usestrix/strix): AI pentesting agents, here pointed at a REST API
# through its OpenAPI schema plus the base URL of the running API.
#
# Normally Strix starts a separate "sandbox" container (with the agents' tools) through the host's Docker.
# Here instead everything runs in this single container, with no access to Docker:
#  - the image is built from Strix's own sandbox image, so all the tools are already here
#  - Strix is installed on top, and told to run the agents' commands locally, in this same container
# This is not a setup supported by Strix: it relies on some of its internals (see /strix-wfe.py)
#
# Environment variables, besides the usual SCHEMA_FILE_PATH, HOST, PORT, OUTPUT_FOLDER, EXTRA_CONFIGS:
#    LLM_NAME      model name, as the provider calls it, e.g. qwen4:35b-a3b or deepseek-flash
#    LLM_API_BASE  OpenAI-compatible base URL of the provider, e.g. http://host.docker.internal:11434/v1 (Ollama)
#                  or https://api.deepseek.com
#    LLM_API_KEY   API key of the provider (for a local model like Ollama, any dummy value)
# Same convention as for AutoRestTest.

# Dec 2026: the sandbox image used by strix-agent 1.8.0 (its STRIX_IMAGE default)
FROM ghcr.io/usestrix/strix-sandbox:1.4.2

USER root

# Strix in its own virtual environment, separated from the one of the agents' tools (/app/.venv)
# Dec 2026: 1.8.0 is the latest version on PyPI (1.8.1 is only tagged on GitHub)
RUN python3 -m venv /opt/strix && /opt/strix/bin/pip install --no-cache-dir strix-agent==1.8.0

# Launcher of Strix, registering a sandbox backend that runs the agents' commands in this container
COPY <<'PY' /strix-wfe.py
import sys
from pathlib import Path

from agents.sandbox.sandboxes.unix_local import (
    UnixLocalSandboxClient,
    UnixLocalSandboxClientOptions,
    UnixLocalSandboxSession,
)

import strix.interface.main
from strix.runtime.backends import register_backend

# the module, not the function strix.interface.main (same name) that the package exports
strix_main = sys.modules["strix.interface.main"]


async def _local_backend(*, image, manifest, exposed_ports, bind_mounts=None):
    # Keep the workspace in /workspace, where Strix tells the agents to look.
    # With the default root "/workspace", the SDK would move it to a new temp folder instead.
    manifest = manifest.model_copy(update={"root": "/workspace/"})
    client = UnixLocalSandboxClient()
    session = await client.create(
        manifest=manifest, options=UnixLocalSandboxClientOptions(exposed_ports=exposed_ports)
    )
    await session.start()
    return client, session


# The SDK copies into the workspace only local folders under the current directory (the output folder),
# but Strix stages the OpenAPI schema under /tmp. Its paths are all absolute: let them be read from anywhere.
UnixLocalSandboxSession._manifest_base_dir = lambda self: Path("/")


# not supporting bind mounts: local sources (e.g., the OpenAPI schema) are copied into the workspace
register_backend("local", _local_backend, supports_bind_mounts=False)

# at startup, Strix checks for the Docker CLI and pulls the sandbox image: not needed here
strix_main.check_docker_installed = lambda: None
strix_main.pull_docker_image = lambda: None

sys.argv[0] = "strix"
sys.exit(strix_main.main())
PY

# Wrapper run at container start (after the sandbox's own entrypoint, which starts the Caido proxy).
# There is no time budget here: Strix has no such option, and the run is stopped from outside when it
# goes over time. When stopped, the signal is passed on to Strix, which then saves its results.
COPY <<'SCRIPT' /run.sh
#!/bin/sh

mkdir -p "${OUTPUT_FOLDER}"
# results are written under ./strix_runs/<run-name>/
cd "${OUTPUT_FOLDER}"

# The sandbox entrypoint routes all HTTP traffic through the Caido proxy. That is for the agents'
# commands only (Strix sets it again for them): Strix's own calls, e.g. to the LLM, go direct.
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY all_proxy NO_PROXY no_proxy

# Strix reads LLM_API_KEY and LLM_API_BASE directly from the environment, with these same names.
# Only the model name needs mapping: the "openai/" prefix tells Strix to use the OpenAI-compatible
# endpoint at LLM_API_BASE, whatever the provider (Ollama, DeepSeek, OpenRouter, vLLM, ...)
export STRIX_LLM="openai/${LLM_NAME}"
# an empty value would be taken as the endpoint/key: drop them, to use the provider's defaults
if [ -z "${LLM_API_BASE}" ]; then
    unset LLM_API_BASE
fi
if [ -z "${LLM_API_KEY}" ]; then
    unset LLM_API_KEY
fi

# Strix abandons an LLM turn if no output arrives within 120s, or if the turn lasts over 600s. Fine for cloud
# models, but a local model can take several minutes just to read Strix's first prompt (~60k tokens).
# So, no such limits by default (0 = disabled), and a long timeout for each request.
export LLM_STREAM_FIRST_EVENT_TIMEOUT="${LLM_STREAM_FIRST_EVENT_TIMEOUT:-0}"
export LLM_STREAM_TOTAL_TIMEOUT="${LLM_STREAM_TOTAL_TIMEOUT:-0}"
export LLM_TIMEOUT="${LLM_TIMEOUT:-1800}"

export STRIX_RUNTIME_BACKEND=local
export STRIX_TELEMETRY="${STRIX_TELEMETRY:-0}"

/opt/strix/bin/python /strix-wfe.py \
    --non-interactive \
    --target "${SCHEMA_FILE_PATH}" \
    --target "http://${HOST}:${PORT}" \
    ${AUTH_FILE_PATH:+--instruction} ${AUTH_FILE_PATH:+"Perform authentication using credentials as specified in Web Fuzzing Commons (WFC) file at: ${AUTH_FILE_PATH}"} \
    ${EXTRA_CONFIGS} &
pid=$!

trap 'kill -TERM "$pid" 2>/dev/null' INT TERM

wait "$pid"
status=$?
# 'wait' returns early when a signal is trapped: wait for Strix to actually finish
while kill -0 "$pid" 2>/dev/null; do
    wait "$pid"
    status=$?
done

exit $status
SCRIPT

RUN chmod +x /run.sh

USER pentester

ENTRYPOINT ["docker-entrypoint.sh", "/run.sh"]
