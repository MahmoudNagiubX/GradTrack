"""Behave hooks for acceptance tests against a running GradTrack API."""

import os
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


def before_all(context):
    context.api_base_url = os.environ.get(
        "GRADTRACK_ACCEPTANCE_API_URL", "http://127.0.0.1:8000"
    ).rstrip("/")
    request = Request(f"{context.api_base_url}/health", method="GET")
    try:
        with urlopen(request, timeout=3) as response:
            if response.status != 200:
                raise RuntimeError("GradTrack API health check did not return 200")
    except (HTTPError, URLError, TimeoutError) as error:
        raise RuntimeError(
            "GradTrack API is not reachable at "
            f"{context.api_base_url}; start the migrated PostgreSQL-backed API first"
        ) from error


def before_scenario(context, _scenario):
    context.accounts = {}
    context.tokens = {}
    context.team = None
    context.milestone = None
    context.task = None
    context.submission = None
    context.response = None
    context.response_data = None
