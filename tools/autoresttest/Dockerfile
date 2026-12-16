# syntax=docker/dockerfile:1
FROM python:3.10
# based from https://github.com/selab-gatech/autoresttest/blob/main/Dockerfile

RUN apt-get update && apt-get install -y git

RUN git clone https://github.com/selab-gatech/autoresttest.git

#  Oct 10 2026
RUN git checkout rest-league-2027

WORKDIR /app

COPY . /app

RUN pip install --no-cache-dir -r requirements.txt

ENV PYTHONPATH=/app/src

# Wrapper run at container start: creates configurations.toml from environment variables,
# then runs the CMD
COPY <<'SCRIPT' /app/run.sh
#!/bin/sh
set -e

cat > /app/configurations.toml <<EOF
[api]
override_url = true
host = "${HOST}"
port = ${PORT}

[llm]
engine = "${LLM_NAME}"
api_base = "${LLM_API_BASE}"
EOF

exec python3 -m autoresttest.autoresttest --skip-wizard --spec ${SCHEMA_FILE_PATH} --time ${TIME_SECONDS} ${EXTRA_CONFIGS}
SCRIPT

RUN chmod +x run.sh

ENTRYPOINT ["./run.sh"]

