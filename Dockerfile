#
# Builder stage for pandoc-plot
#
FROM "haskell:9.10" AS builder
RUN apt-get update && apt-get install -y --no-install-recommends \
    zlib1g-dev \
    && apt-get clean
RUN cabal update
RUN cabal install pandoc-plot \
    --install-method=copy \
    --overwrite-policy=always \
    --installdir=/usr/local/bin \
    --jobs=1 \
    --verbose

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
RUN pip3 install --break-system-packages \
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
# バージョンは固定しない。--mirror-only は 02packages (最新版のみ) で解決する
# ため、@X.Y で固定すると新版が出た時点で「Found 2.01 which doesn't satisfy
# == 1.0202」となりビルドが落ちる
RUN cpanm --mirror https://cpan.metacpan.org/ --mirror-only --notest --quiet  \
    App::Greple::xlate \
    && rm -fr ~/.cpanm
# httpx は llm が import しているが依存宣言が無い。openai 3.0 が httpx2 に
# 移行したことで暗黙の供給元が消え、llm 起動時に ModuleNotFoundError になる
# ため明示的に入れる (llm 側が宣言したら外してよい)
RUN pip3 install --break-system-packages \
    deepl \
    llm \
    httpx \
 && PIP_BREAK_SYSTEM_PACKAGES=1 llm install \
    llm-gemini llm-claude-3 llm-perplexity llm-openrouter \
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
RUN pip3 install --break-system-packages \
    pandoc-embedz[all]==1.0.0 \
 && pip3 cache purge

ENTRYPOINT []
CMD [ "/bin/bash" ]
