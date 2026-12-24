#
# Base image, and the version of pandoc in it
#
FROM "pandoc/core:latest-ubuntu" AS core
RUN pandoc --version | sed -n '1s/^pandoc //p' > /pandoc-version

#
# Builder stage for pandoc-plot
#
# フィルターは pandoc 本体と pandoc-types の版が合わないと動かないので、
# 最新の pandoc ではなく、ベースイメージの pandoc と同じ版でビルドする
FROM "haskell:9.10" AS builder
RUN apt-get update && apt-get install -y --no-install-recommends \
    zlib1g-dev \
    && apt-get clean
RUN cabal update
COPY --from=core /pandoc-version /
RUN cabal install pandoc-plot \
    --constraint="pandoc == $(cat /pandoc-version)" \
    --install-method=copy \
    --overwrite-policy=always \
    --installdir=/usr/local/bin

#
# TexLive stage
#
FROM "paperist/texlive-ja:latest" AS texlive

#
# Main stage
#
FROM "pandoc/core:latest-ubuntu"
ENV HOME=/root

ENV LANG=ja_JP.UTF-8
ENV LC_CTYPE=ja_JP.UTF-8
RUN apt-get update && \
    apt-get -y upgrade \
    && apt-get install -y locales \
    && echo "ja_JP.UTF-8 UTF-8" >> /etc/locale.gen \
    && locale-gen \
    && :

COPY --from=texlive /usr/local/texlive /usr/local/texlive
COPY --from=texlive /usr/local/bin     /usr/local/bin
ENV PATH="/usr/local/bin/texlive:$PATH"

#
# basic package
#
RUN apt-get update -y \
 && apt-get install -y --no-install-recommends \
    git \
    make \
    curl \
    unzip \
    perl \
    python3-dev \
    python3-pip \
    python3-numpy \
    python3-scipy \
 && apt-get -y clean \
 && rm -rf /var/lib/apt/lists/*

#
# mermaid-cli (mmdc) with chromium
#
RUN apt-get update -y \
 && apt-get install -y --no-install-recommends \
    nodejs \
    npm \
    ca-certificates \
    fonts-liberation \
    libasound2t64 \
    libatk-bridge2.0-0 \
    libatk1.0-0 \
    libcups2 \
    libdbus-1-3 \
    libdrm2 \
    libgbm1 \
    libgtk-3-0 \
    libnspr4 \
    libnss3 \
    libxcomposite1 \
    libxdamage1 \
    libxfixes3 \
    libxkbcommon0 \
    libxrandr2 \
    xdg-utils \
 && apt-get -y clean \
 && rm -rf /var/lib/apt/lists/*
# Install chromium from Debian repository (works on both amd64 and arm64)
RUN echo "deb [trusted=yes] http://deb.debian.org/debian bookworm main" > /etc/apt/sources.list.d/debian.list \
 && apt-get update -y \
 && apt-get install -y --no-install-recommends chromium \
 && rm /etc/apt/sources.list.d/debian.list \
 && apt-get update -y \
 && apt-get -y clean \
 && rm -rf /var/lib/apt/lists/*
ENV PUPPETEER_SKIP_DOWNLOAD=true
ENV PUPPETEER_EXECUTABLE_PATH=/usr/bin/chromium
RUN npm install -g @mermaid-js/mermaid-cli

#
# additional package
#
# contourpy 1.4 (matplotlib の依存) が numpy>=2.0 を要求するが、apt の
# numpy 1.26 は RECORD が無く pip で入れ替えられずビルドが止まる。
# numpy 2 を重ねると numpy 1 向けにビルドされた apt の pandas/scipy/
# statsmodels が壊れるため、contourpy を 1.4 未満に抑えて numpy 1.26 を保つ
RUN pip3 install --break-system-packages \
    "contourpy<1.4" \
    japanize-matplotlib \
    plotly \
    pandocfilters \
    kaleido \
    pantable \
    openpyxl \
 && pip3 cache purge
RUN apt-get update -y \
 && apt-get install -y --no-install-recommends \
    python3-matplotlib \
    python3-statsmodels \
    fonts-noto-cjk \
 && apt-get -y clean \
 && rm -rf /var/lib/apt/lists/*

#
# translation tools
#
RUN apt-get update -y \
 && apt-get install -y --no-install-recommends \
    gcc \
    cpanminus \
 && apt-get -y clean \
 && rm -rf /var/lib/apt/lists/*
ARG XLATE_MIN_VERSION=2.02
# 最低バージョンを保証しつつ、それ以上の新版があれば採用する。
# @X.Y の完全固定は 02packages に過去版が載らないため使用しない。
RUN cpanm --mirror https://cpan.metacpan.org/ --mirror-only --notest --quiet  \
    "App::Greple::xlate~${XLATE_MIN_VERSION}" \
 && rm -fr ~/.cpanm
# httpx は llm が import しているが依存宣言が無い。openai 3.0 が httpx2 に
# 移行したことで暗黙の供給元が消え、llm 起動時に ModuleNotFoundError になる
# ため明示的に入れる (llm 側が宣言したら外してよい)
# brotli は apt の python3-brotli (1.1.0, python3-fonttools の依存) が入って
# いるが、httpx2 の展開処理は brotli 1.2 以降の API (output_buffer_limit 引数)
# を使うため、brotli 圧縮で返るストリーミングなしの応答で TypeError になり
# "Connection error." と報告される。apt 版は matplotlib が依存していて apt
# では消せないので、pip で新しい版を /usr/local 側に入れる (このとき pip が
# apt 版の brotli.py と egg-info を消すが、dpkg 上はインストール済みのまま)
RUN pip3 install --break-system-packages \
    deepl \
    llm \
    httpx \
    "brotli>=1.2" \
 && PIP_BREAK_SYSTEM_PACKAGES=1 llm install \
    llm-gemini llm-anthropic llm-perplexity llm-openrouter \
 && pip3 cache purge

#
# Copy pandoc-plot from builder stage
#
COPY --from=builder /usr/local/bin/pandoc-plot /usr/local/bin/

WORKDIR /app

COPY root /root
RUN  cd /root && for rc in inputrc bashrc; do cat $rc >> $HOME/.$rc; done
RUN echo '{"args":["--no-sandbox","--disable-setuid-sandbox"]}' > /root/puppeteer.json

#
# pandoc-embedz (separate layer for quick updates)
#
# pandas 3.1 以降は numpy>=2.0.2 を要求し、apt の numpy 1.26 を入れ替え
# られずに止まるため 3.0 系に抑える (上の contourpy と同じ理由)
RUN pip3 install --break-system-packages \
    "pandas<3.1" \
    pandoc-embedz[all]==1.1.0 \
 && pip3 cache purge

ENTRYPOINT []
CMD [ "/bin/bash" ]
