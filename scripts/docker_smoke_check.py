"""Check the synthetic ECU OCR flow through the running container proxy."""

from __future__ import annotations

import json
import os
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen
from uuid import uuid4

API_BASE_URL = os.environ.get(
    "GRADTRACK_DOCKER_API_URL", "http://127.0.0.1:8080/api"
).rstrip("/")
FIXTURE_PATH = Path(
    os.environ.get(
        "GRADTRACK_SYNTHETIC_OCR_FIXTURE",
        "src/backend/tests/fixtures/university_id/english_clean_synthetic.png",
    )
)


def main() -> int:
    """Require usable synthetic English suggestions without printing their values."""
    image = FIXTURE_PATH.read_bytes()
    boundary = f"gradtrack-{uuid4().hex}"
    body = b"\r\n".join(
        (
            f"--{boundary}".encode(),
            b'Content-Disposition: form-data; name="image"; filename="synthetic.png"',
            b"Content-Type: image/png",
            b"",
            image,
            f"--{boundary}--".encode(),
            b"",
        )
    )
    request = Request(
        f"{API_BASE_URL}/auth/university-id/scan",
        data=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
        method="POST",
    )

    try:
        with urlopen(request, timeout=25) as response:
            payload = json.loads(response.read())
    except (HTTPError, URLError, TimeoutError, json.JSONDecodeError) as error:
        status = getattr(error, "code", "unavailable")
        print(f"Synthetic OCR smoke check failed (HTTP/status {status}).")
        return 1

    name = payload.get("suggested_full_name")
    student_number = payload.get("suggested_student_number")
    if (
        not isinstance(name, str)
        or not name.strip()
        or not isinstance(student_number, str)
        or not student_number.isdigit()
        or payload.get("manual_entry_required") is not False
    ):
        print("Synthetic OCR did not return both required suggestions.")
        return 1

    print("Synthetic OCR returned both editable fields; values were omitted from logs.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
