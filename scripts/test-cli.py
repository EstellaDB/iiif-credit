"""Check the actual native report command with filenames, stdin and failures."""

import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory


def report(*args, data=b"", code=0):
    proc = subprocess.run(
        ["moon", "run", "--target", "native", "cmd/report", "--", *args],
        input=data, capture_output=True, timeout=60
    )
    assert proc.returncode == code, (args, proc.returncode, proc.stderr)
    if code == 2:
        assert proc.stderr and not proc.stdout
        return None
    return json.loads(proc.stdout)


example = Path("fixtures/example.json").read_bytes()
expected = json.loads(Path("sample-report.json").read_bytes())
assert report() == expected == report("fixtures/example.json")
assert expected["credits"][0] == json.loads(Path("selected-credit.json").read_bytes())

# The filename must control the result. Replaying a baked-in example would fail.
with TemporaryDirectory() as tmp:
    filename = Path(tmp) / "test input.json"
    report(str(filename), code=2)
    changed = example.replace(b"image-2.jpg", b"different.jpg")
    filename.write_bytes(changed)
    result = report(str(filename))
    assert result == report("-", data=changed)
    assert result["credits"][0]["image_id"] == "https://example.invalid/different.jpg"
    assert result["credits"][1]["image_rights_declared"] is False
    assert result["credits"][1]["rights_status"] == "declared_review_required"
    report(str(filename), "extra", code=2)

report("-", data=b"\xff", code=2)
duplicate = report("-", data=b'{"rights":null,"rights":true}', code=1)
assert duplicate["status"] == "invalid_json" and not duplicate["credits"]
partial = report("-", data=example.replace(b'"width": 100', b'"width": 0'), code=1)
assert partial["status"] == "partial_review_required" and len(partial["credits"]) == 2
print("Native CLI passed (file, stdin, golden outputs, changed input, errors).")

