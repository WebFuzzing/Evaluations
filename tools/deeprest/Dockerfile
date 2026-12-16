# syntax=docker/dockerfile:1
# Based on https://github.com/SeUniVr/RestTestGen/blob/main/DeepREST.dockerfile
FROM gradle:8.14-jdk17 AS java-builder

RUN apt-get update && apt-get install -y git

WORKDIR /app

RUN git clone https://github.com/SeUniVr/RestTestGen.git .

#  Dec 14, 2025, v25.12
RUN git checkout 63c1963473dc1b5de0bb2c217bf31f77c392cf84

RUN gradle clean build -x test

FROM python:3.12-slim-bookworm AS runtime

WORKDIR /app

COPY --from=java-builder /app/build/libs/*-all.jar ./rtg.jar

COPY --from=java-builder /app/src/main/python/deeprest /app

RUN apt-get update && apt-get install -y openjdk-17-jre-headless && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir -r requirements.txt

RUN chmod +x entrypoint.sh

RUN mkfifo /app/j2p /app/p2j

# Custom WFE configurations to pass parameters
RUN printf "apiUnderTest: sut\n" >> rtg-config.yml

# Wrapper run at container start: sets up the SUT config from environment variables,
# then hands over to the original entrypoint.sh (with the same arguments)
COPY <<'SCRIPT' /app/setup-sut.sh
#!/bin/sh
set -e

: "${SCHEMA_FILE_PATH:?SCHEMA_FILE_PATH is not set}"
: "${HOST:?HOST is not set}"
: "${PORT:?PORT is not set}"

SPEC_DIR=/app/apis/sut/specifications
mkdir -p "$SPEC_DIR"
cp "$SCHEMA_FILE_PATH" "$SPEC_DIR/"

SPEC_NAME=$(basename "$SCHEMA_FILE_PATH")

cat > /app/apis/sut/api-config.yml <<EOF
specificationFileName: "${SPEC_NAME}"
host: "http://${HOST}:${PORT}"
EOF

# RestTestGen writes its results to /app/apis/sut/results/ : make that a link to the mounted ${OUTPUT_FOLDER}
ln -sfn "$OUTPUT_FOLDER" /app/apis/sut/results

exec ./entrypoint.sh "$@"
SCRIPT

RUN chmod +x setup-sut.sh

ENTRYPOINT ["./setup-sut.sh"]