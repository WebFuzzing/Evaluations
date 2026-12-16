# syntax=docker/dockerfile:1
# Strix (https://github.com/usestrix/strix): AI pentesting agents, here pointed at a REST API
# through its OpenAPI schema plus the base URL of the running API.
#
# Strix runs its tools in a separate "sandbox" container that it starts itself through Docker.
# So this container needs the host's Docker daemon:
#    -v /var/run/docker.sock:/var/run/docker.sock
# The sandbox image (STRIX_IMAGE, ~GBs) is pulled on the host at the first run.
#
# Environment variables, besides the usual SCHEMA_FILE_PATH, HOST, PORT, TIME_SECONDS, OUTPUT_FOLDER, EXTRA_CONFIGS:
#    LLM_NAME      model in LiteLLM format, e.g. openai/gpt-4o-mini  (passed to Strix as STRIX_LLM)
#    LLM_API_KEY   API key of the LLM provider (read directly by Strix)
#    LLM_API_BASE  optional, custom endpoint of the LLM provider (read directly by Strix)

FROM docker:29-cli AS docker-cli

FROM python:3.12-slim

# Strix refuses to start if the 'docker' CLI is not on the PATH (it then talks to the daemon via the socket)
COPY --from=docker-cli /usr/local/bin/docker /usr/local/bin/docker

# Dec 2026: 1.8.0 is the latest version on PyPI (1.8.1 is only tagged on GitHub)
RUN pip install --no-cache-dir strix-agent==1.8.0

# Strix copies the OpenAPI schema to a temp folder in THIS container, and then asks the Docker daemon to
# bind-mount that folder into the sandbox. But the daemon runs on the host, where that path does not exist.
# So, register the same Docker backend under another name, declared as not supporting bind mounts:
# Strix then uploads the schema into the sandbox instead (as it does for remote runtimes).
COPY <<'PY' /strix-wfe.py
import sys

from strix.runtime.backends import get_backend, register_backend

register_backend("docker-copy", get_backend("docker"), supports_bind_mounts=False)

from strix.interface.main import main

sys.argv[0] = "strix"
sys.exit(main())
PY

# Wrapper run at container start. There is no time budget here: Strix has no such option, and the run is
# stopped from outside when it goes over time. When stopped, the signal is passed on to Strix (which then
# saves its results with status "interrupted"), and any sandbox container left behind is removed.
COPY <<'SCRIPT' /run.sh
#!/bin/sh

mkdir -p "${OUTPUT_FOLDER}"
# results are written under ./strix_runs/<run-name>/
cd "${OUTPUT_FOLDER}"

# Strix reads LLM_API_KEY and LLM_API_BASE directly from the environment, with these same names.
# Only the model name needs mapping.
export STRIX_LLM="${LLM_NAME}"
# an empty LLM_API_BASE would be taken as the endpoint: drop it, to use the provider's default one
if [ -z "${LLM_API_BASE}" ]; then
    unset LLM_API_BASE
fi

export STRIX_RUNTIME_BACKEND=docker-copy
export STRIX_TELEMETRY="${STRIX_TELEMETRY:-0}"
# label put on the sandbox container, to find it for clean up. hostname is the id of this container
export STRIX_RUN_ID="wfe-$(hostname)"

python3 /strix-wfe.py \
    --non-interactive \
    --target "${SCHEMA_FILE_PATH}" \
    --target "http://${HOST}:${PORT}" \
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

docker ps -aq --filter "label=strix-run-id=${STRIX_RUN_ID}" | xargs -r docker rm -f > /dev/null 2>&1

exit $status
SCRIPT

RUN chmod +x /run.sh

ENTRYPOINT ["/run.sh"]
