#!/usr/bin/env bash
# kaggle_push.sh <kernel-name> <script-path> [kernel_sources-json] [dataset_sources-json]
# Starts private kernel qaysaldharif/<kernel-name> running <script-path>.
# GPU=1 (default): asks for a T4, then any GPU.  GPU=0: CPU kernel (never waits in the GPU queue).
set -euo pipefail
name=$1; script=$2; srcs=${3:-[]}; dsets=${4:-[]}; gpu=${GPU:-1}
k=$(mktemp -d); cp "$script" "$k/"
meta() { python3 - "$name" "$(basename "$script")" "$srcs" "$dsets" "$gpu" "$1" "$k" <<'PY'
import json, sys
name, code, srcs, dsets, gpu, extra, k = sys.argv[1:]
m = {"id": f"qaysaldharif/{name}", "title": name, "code_file": code, "language": "python",
     "kernel_type": "script", "is_private": True, "enable_gpu": gpu == "1", "enable_internet": True,
     "dataset_sources": json.loads(dsets), "competition_sources": [], "kernel_sources": json.loads(srcs)}
m.update(json.loads(extra))
json.dump(m, open(f"{k}/kernel-metadata.json", "w"))
PY
}
# kaggle exits 0 even when it refuses a push ("Kernel push error: Maximum batch CPU session count of 5 reached"),
# so success is read from its output
push() { o=$(kaggle kernels push -p "$k" 2>&1) || true; echo "$o"; echo "$o" | grep -q "successfully pushed"; }
if [ "$gpu" = 1 ]; then meta '{"machine_shape":"NvidiaTeslaT4"}'; else meta '{}'; fi
push || { meta '{}'; push; }
