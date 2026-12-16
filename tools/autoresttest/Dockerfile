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

CMD ["python3", "-m", "autoresttest.autoresttest"]
