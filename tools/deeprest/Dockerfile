# Based on https://github.com/SeUniVr/RestTestGen/blob/main/DeepREST.dockerfile
FROM gradle:8.14-jdk17 AS java-builder

RUN apt-get update && apt-get install -y git

RUN git clone https://github.com/SeUniVr/RestTestGen.git

#  Dec 14, 2025, v25.12
RUN git checkout 63c1963473dc1b5de0bb2c217bf31f77c392cf84

WORKDIR /app

COPY build.gradle* ./
COPY src/ ./src/

RUN gradle clean build -x test

FROM python:3.12-slim-bookworm AS runtime

WORKDIR /app

COPY --from=java-builder /app/build/libs/*-all.jar ./rtg.jar

COPY ./src/main/python/deeprest /app

RUN apt-get update && apt-get install -y openjdk-17-jre-headless && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir -r requirements.txt

RUN chmod +x entrypoint.sh

RUN mkfifo /app/j2p /app/p2j

# Custom WFE configurations to pass parameters
RUN touch rtg-config.yml

RUN cat "apiUnderTest: sut\n" >> rtg-config.yml

ENTRYPOINT ["./entrypoint.sh"]