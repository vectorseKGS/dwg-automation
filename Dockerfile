# --- Build stage ---
# Ubuntu 24.04 ships GCC 13 by default, matching the GCC-13 ODA SDK kit.
# Debian bookworm only offers gcc-11/gcc-12, so it can't be pinned to 13.
FROM ubuntu:24.04 AS build

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    cmake \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY CMakeLists.txt .
COPY cmake ./cmake
COPY src ./src

RUN cmake -B build -DCMAKE_BUILD_TYPE=Release && \
    cmake --build build --config Release

# --- Runtime stage ---
FROM ubuntu:24.04 AS runtime

WORKDIR /app
COPY --from=build /app/build/dwg_automation .

ENTRYPOINT ["./dwg_automation"]
