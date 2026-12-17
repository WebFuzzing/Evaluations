# syntax=docker/dockerfile:1
FROM python:3.10
# based from https://github.com/selab-gatech/autoresttest/blob/main/Dockerfile

RUN apt-get update && apt-get install -y git

WORKDIR /app

RUN git clone https://github.com/selab-gatech/autoresttest.git .

#  Oct 10 2026
RUN git checkout rest-league-2027

# requirements.txt starts with "python==3.10.14", which is not a package pip can install (the base image
# already provides Python 3.10): skip that line
RUN grep -v '^python==' requirements.txt > /tmp/requirements.txt && pip install --no-cache-dir -r /tmp/requirements.txt

ENV PYTHONPATH=/app/src

# Wrapper run at container start: creates configurations.toml from environment variables,
# links the results folder to ${OUTPUT_FOLDER}, then runs AutoRestTest
COPY <<'SCRIPT' /app/run.sh
#!/bin/sh
set -e

# LLM settings, same convention as for Strix:
#    LLM_NAME      model name, as the provider calls it, e.g. qwen4:35b-a3b or deepseek-flash
#    LLM_API_BASE  OpenAI-compatible base URL of the provider, e.g. http://host.docker.internal:11434/v1 (Ollama)
#                  or https://api.deepseek.com
#    LLM_API_KEY   API key of the provider. AutoRestTest reads it from API_KEY, and requires it unless the
#                  LLM is on localhost: so, for a local model like Ollama reached from here, any dummy value
export API_KEY="${LLM_API_KEY}"

# Besides the custom options, the loader requires the following settings to be present
# (no defaults in the code): values taken from configurations.toml.example.
# [spec].location and [request_generation].time_duration are overridden by --spec and --time
cat > /app/configurations.toml <<EOF
[api]
override_url = true
host = "${HOST}"
port = ${PORT}

[llm]
engine = "${LLM_NAME}"
api_base = "${LLM_API_BASE}"
creative_temperature = 1.0
strict_temperature = 1.0

[spec]
location = "${SCHEMA_FILE_PATH}"

[agents.header]
enabled = false

[agent]

[cache]
use_cached_graph = false
use_cached_table = false

[q_learning]
learning_rate = 0.1
discount_factor = 0.9
max_exploration = 1.0

[request_generation]
time_duration = ${TIME_SECONDS}
mutation_rate = 0.2
EOF

# AutoRestTest writes its results to /app/data/<spec file name without extension>
SPEC_FILE_NAME=$(basename "${SCHEMA_FILE_PATH}")
mkdir -p /app/data "${OUTPUT_FOLDER}"
ln -sfn "${OUTPUT_FOLDER}" "/app/data/${SPEC_FILE_NAME%.*}"

exec python3 -m autoresttest.autoresttest --skip-wizard --spec "${SCHEMA_FILE_PATH}" --time ${TIME_SECONDS} ${EXTRA_CONFIGS}
SCRIPT

RUN chmod +x run.sh

ENTRYPOINT ["./run.sh"]
