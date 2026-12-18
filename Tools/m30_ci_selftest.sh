#!/bin/bash
set +e
# M30/M32: compile the self-test without optimization so CI finishes fast.
swiftc -Onone \
  Vice/Renderer/Math.swift Vice/Renderer/PassTimestampRecorder.swift Vice/Renderer/ProceduralMesh.swift \
  Vice/Renderer/CityMeshes*.swift \
  Vice/Core/*.swift \
  Tools/M1SelfTest/main.swift \
  -o /tmp/vice-m11-selftest > /tmp/selftest-compile.log 2>&1
COMPILE=$?
if [ "$COMPILE" -ne 0 ]; then
  grep -E "error:" /tmp/selftest-compile.log | head -40 | sed 's/%/%25/g' | while IFS= read -r line; do
    echo "::error title=SelfTestCompile::$line"
  done
  tail -n 12 /tmp/selftest-compile.log
  exit $COMPILE
fi
/tmp/vice-m11-selftest > /tmp/m11-selftest.log 2>&1
STATUS=$?
tail -n 40 /tmp/m11-selftest.log
if [ "$STATUS" -ne 0 ]; then
  LINES=$(grep -E "FAIL:|self-test FAILED|Fatal|error" /tmp/m11-selftest.log | head -40 | sed 's/%/%25/g')
  if [ -z "$LINES" ]; then LINES=$(tail -n 6 /tmp/m11-selftest.log | sed 's/%/%25/g'); fi
  printf '%s\n' "$LINES" | while IFS= read -r line; do
    echo "::error title=SelfTest::$line"
  done
fi
exit $STATUS
