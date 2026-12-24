#!/bin/bash
# Turns every .clusterfuzzlite/*_fuzzer.py into a standalone executable in $OUT.
set -euo pipefail

python3 -m pip install --require-hashes -r requirements/runtime.txt

for target in .clusterfuzzlite/*_fuzzer.py; do
    name="$(basename "$target" .py)"
    pyinstaller --distpath "$OUT" --onefile --paths . --name "$name.pkg" "$target"
    # ClusterFuzzLite finds fuzzers by the string LLVMFuzzerTestOneInput. The code
    # is pure Python, so the sanitizer runtime is not preloaded.
    cat > "$OUT/$name" <<WRAPPER
#!/bin/sh
# LLVMFuzzerTestOneInput
exec "\$(dirname "\$0")/$name.pkg" "\$@"
WRAPPER
    chmod +x "$OUT/$name"
done
