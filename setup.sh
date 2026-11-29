#!/usr/bin/env bash
set -euo pipefail

OPENCL_ROOT="${OPENCL_ROOT:-$HOME/.local/opencl}"
BUILD_DIR="/tmp/ocl_build"

echo "=== OpenCL local setup for 42 session ==="
echo "Target prefix: $OPENCL_ROOT"

mkdir -p "$OPENCL_ROOT" "$BUILD_DIR"

if [ ! -f "$OPENCL_ROOT/include/CL/cl.h" ] || [ ! -f "$OPENCL_ROOT/include/CL/cl_gl.h" ]; then
    echo "[1/2] Installing OpenCL-Headers..."
    rm -rf "$BUILD_DIR/OpenCL-Headers" "$BUILD_DIR/build-headers"
    git clone --depth 1 https://github.com/KhronosGroup/OpenCL-Headers.git "$BUILD_DIR/OpenCL-Headers"
    cmake -S "$BUILD_DIR/OpenCL-Headers" -B "$BUILD_DIR/build-headers" \
        -DCMAKE_INSTALL_PREFIX="$OPENCL_ROOT"
    cmake --build "$BUILD_DIR/build-headers" -j
    cmake --install "$BUILD_DIR/build-headers"
else
    echo "[1/2] OpenCL headers already present in $OPENCL_ROOT/include"
fi

if [ ! -f "$OPENCL_ROOT/lib64/libOpenCL.so" ] && [ ! -f "$OPENCL_ROOT/lib/libOpenCL.so" ]; then
    echo "[2/2] Installing OpenCL-ICD-Loader..."
    rm -rf "$BUILD_DIR/OpenCL-ICD-Loader" "$BUILD_DIR/build-loader"
    git clone --depth 1 https://github.com/KhronosGroup/OpenCL-ICD-Loader.git "$BUILD_DIR/OpenCL-ICD-Loader"
    cmake -S "$BUILD_DIR/OpenCL-ICD-Loader" -B "$BUILD_DIR/build-loader" \
        -DCMAKE_INSTALL_PREFIX="$OPENCL_ROOT" \
        -DOPENCL_ICD_LOADER_HEADERS_DIR="$OPENCL_ROOT/include"
    cmake --build "$BUILD_DIR/build-loader" -j
    cmake --install "$BUILD_DIR/build-loader"
else
    echo "[2/2] OpenCL ICD loader already present in $OPENCL_ROOT"
fi

if [ -d "$OPENCL_ROOT/lib64" ]; then
    LIB_DIR="$OPENCL_ROOT/lib64"
else
    LIB_DIR="$OPENCL_ROOT/lib"
fi

echo ""
echo "ICD vendors in /etc/OpenCL/vendors:"
ls -la /etc/OpenCL/vendors 2>/dev/null || echo "None found"

echo ""
echo "Run this in your current shell before building/running:"
echo "  export OPENCL_ROOT=\"$OPENCL_ROOT\""
echo "  export LD_LIBRARY_PATH=\"$LIB_DIR:\${LD_LIBRARY_PATH:-}\""