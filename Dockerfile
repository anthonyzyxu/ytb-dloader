# staging 測試用 image：在 ubuntu:26.04（= Xubuntu 26.04 的基底）上驗證
#   1) 腳本在目標 bash 的相容性（63 項 stub 測試）
#   2) 真實 install.sh 能否抓到官方 yt-dlp
FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive

# install.sh 需要 curl 抓 yt-dlp；node 是 yt-dlp 2026 抓 YouTube 需要的 JS runtime
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates nodejs \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY . /app

# 1) 邏輯測試（stub，不需網路）— 驗證目標 bash 相容性
RUN bash tests/test_report.sh \
 && bash tests/test_install.sh \
 && bash tests/test_download.sh \
 && bash tests/test_integration.sh \
 && bash tests/test_sudo_chown.sh \
 && echo "=== 63 項 stub 測試 + sudo chown 測試全通過 ==="

# 2) 真實 install.sh（需網路）— 抓官方 yt-dlp 並驗證版本
RUN ./install.sh \
 && ./bin/yt-dlp --version

CMD ["bash"]
