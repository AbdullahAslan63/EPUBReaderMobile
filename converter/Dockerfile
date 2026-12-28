FROM node:22-bookworm

# ocrmypdf + calibre eski hattır; yeni hat (worker/) yalnızca tesseract kullanır.
RUN apt-get update && apt-get install -y --no-install-recommends \
    calibre \
    epubcheck \
    ocrmypdf \
    python3-venv \
    tesseract-ocr-eng \
    tesseract-ocr-tur \
    && rm -rf /var/lib/apt/lists/*

# En doğru modeller (Apache-2.0). Eski hat dağıtımın modellerinde kalır.
RUN mkdir -p /opt/tessdata && cd /opt/tessdata \
    && for lang in ara eng osd tur; do \
         curl -fsSLO "https://github.com/tesseract-ocr/tessdata_best/raw/4.1.0/$lang.traineddata"; \
       done \
    && printf '%s  %s\n' \
         ab9d157d8e38ca00e7e39c7d5363a5239e053f5b0dbdb3167dde9d8124335896 ara.traineddata \
         8280aed0782fe27257a68ea10fe7ef324ca0f8d85bd2fd145d1c2b560bcb66ba eng.traineddata \
         9cf5d576fcc47564f11265841e5ca839001e7e6f38ff7f7aacf46d15a96b00ff osd.traineddata \
         e0c3338dc17503dc7d335a507c9ae01b2b46cfd07561171e1e1ac55d85e8e438 tur.traineddata \
       | sha256sum -c -

WORKDIR /app
COPY worker/requirements.txt worker/
RUN python3 -m venv /opt/worker \
    && /opt/worker/bin/pip install --no-cache-dir -r worker/requirements.txt
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY src ./src
COPY worker/epubworker ./worker/epubworker
COPY bench ./bench
COPY entrypoint.sh ./

ENV PORT=8080 \
    CONVERTER_DATA_DIR=/data \
    OCR_LANGS=tur+eng \
    WORKER_PYTHON=/opt/worker/bin/python \
    WORKER_TESSDATA=/opt/tessdata \
    HOME=/tmp

RUN mkdir -p /data
VOLUME /data
EXPOSE 8080
ENTRYPOINT ["sh", "/app/entrypoint.sh"]
CMD ["node", "src/index.js"]
