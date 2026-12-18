#!/bin/bash
set -euo pipefail
python3 Tools/generate_m22_assets.py
python3 Tools/generate_m23_assets.py
python3 Tools/generate_m25_assets.py
python3 Tools/generate_m26_assets.py
python3 Tools/generate_m27_assets.py
python3 Tools/generate_m28_assets.py
python3 Tools/generate_m29_assets.py
xcrun -sdk macosx metal -c Vice/Renderer/Shaders.metal -o /tmp/Shaders.air
xcrun -sdk macosx metallib /tmp/Shaders.air -o /tmp/Shaders.metallib
set +e
swiftc -O \
  Vice/Renderer/Math.swift Vice/Renderer/PassTimestampRecorder.swift Vice/Renderer/ProceduralMesh.swift \
  Vice/Renderer/CityMeshes*.swift \
  Vice/Renderer/M21TextureLibrary.swift Vice/Renderer/M23TextureLibrary.swift Vice/Renderer/M23Environment.swift \
  Vice/Core/*.swift \
  Tools/M23Snapshots/main.swift \
  -o /tmp/m23-snapshots > /tmp/snapshot-compile.log 2>&1
STATUS=$?
set -e
if [ "$STATUS" -ne 0 ]; then
  grep -E "error:" /tmp/snapshot-compile.log | head -40 | sed 's/%/%25/g' | while IFS= read -r line; do
    echo "::error title=SnapshotCompile::$line"
  done
  tail -n 12 /tmp/snapshot-compile.log
  exit $STATUS
fi
/tmp/m23-snapshots --metallib /tmp/Shaders.metallib --out /tmp/m23-shots --probe
