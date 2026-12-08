"""English-only OCR parsing for university card profile suggestions.

Extracts suggestions for:
- English full_name (Latin characters)
- student_number

Abstains (returns None) when fields are missing or ambiguous.
"""

from __future__ import annotations

import os
import re
import unicodedata
import warnings
from collections import deque
from dataclasses import dataclass
from io import BytesIO
from math import atan2, degrees
from pathlib import Path
from statistics import mean
from time import monotonic
from typing import TypedDict

import pytesseract
from PIL import Image, ImageChops, ImageFilter, ImageOps
from pytesseract import Output

MAX_UPLOAD_BYTES = 5 * 1024 * 1024
MAX_IMAGE_PIXELS = 20_000_000
MAX_IMAGE_SIDE = 6000
MIN_IMAGE_WIDTH = 100
MIN_IMAGE_HEIGHT = 60
TESSERACT_TIMEOUT_SECONDS = 15
MIN_FIELD_CONFIDENCE = 0.70
MAX_TOTAL_OCR_SECONDS = 15
_CARD_DETECTION_MAX_SIZE = (320, 540)
_SUPPORTED_MEDIA_TYPES = {
    "image/jpeg": "JPEG",
    "image/png": "PNG",
    "image/webp": "WEBP",
}


class OCRUploadError(ValueError):
    """A safe client-facing image validation failure."""

    def __init__(self, status_code: int, message: str) -> None:
        super().__init__(message)
        self.status_code = status_code


class OCREngineUnavailableError(RuntimeError):
    """The local OCR binary or required language data is unavailable."""


class OCRProcessingTimeoutError(RuntimeError):
    """The local OCR process exceeded its bounded execution time."""


def _configure_tesseract_data_directory() -> None:
    """Use an explicit English data directory or discard a blank inherited prefix."""
    configured_directory = os.getenv("GRADTRACK_TESSDATA_DIR", "").strip()
    if configured_directory:
        directory = Path(configured_directory).expanduser()
        try:
            if not directory.is_absolute():
                raise OCREngineUnavailableError
            directory = directory.resolve(strict=True)
            if not directory.is_dir() or not (directory / "eng.traineddata").is_file():
                raise OCREngineUnavailableError
        except (OSError, RuntimeError, ValueError):
            raise OCREngineUnavailableError from None
        os.environ["TESSDATA_PREFIX"] = str(directory)
        return

    inherited_prefix = os.environ.get("TESSDATA_PREFIX")
    if inherited_prefix is not None and not inherited_prefix.strip():
        os.environ.pop("TESSDATA_PREFIX", None)


@dataclass(frozen=True, slots=True)
class OCRSuggestions:
    """Only reviewable profile suggestions and field-level confidence."""

    suggested_full_name: str | None
    suggested_student_number: str | None
    full_name_confidence: float | None
    student_number_confidence: float | None
    manual_entry_required: bool
    message: str


@dataclass(frozen=True, slots=True)
class _OrangeComponent:
    area: int
    x0: int
    y0: int
    x1: int
    y1: int
    slope: float
    intercept: float


def _decode_valid_image(data: bytes, media_type: str) -> Image.Image:
    """Validate and decode a bounded image without writing it to app storage."""
    expected_format = _SUPPORTED_MEDIA_TYPES.get(media_type.lower())
    if expected_format is None:
        raise OCRUploadError(
            415, "Use a JPEG, PNG, or WebP image. Manual entry is available."
        )
    if not data:
        raise OCRUploadError(422, "The image is empty. Continue with manual entry.")
    if len(data) > MAX_UPLOAD_BYTES:
        raise OCRUploadError(413, "The image exceeds the 5 MiB limit.")

    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            with Image.open(BytesIO(data)) as source:
                if source.format != expected_format:
                    raise OCRUploadError(
                        415,
                        "The image content does not match its media type. "
                        "Manual entry is available.",
                    )
                width, height = source.size
                if (
                    width < MIN_IMAGE_WIDTH
                    or height < MIN_IMAGE_HEIGHT
                    or width > MAX_IMAGE_SIDE
                    or height > MAX_IMAGE_SIDE
                    or width * height > MAX_IMAGE_PIXELS
                ):
                    raise OCRUploadError(
                        422,
                        "The image dimensions are outside the supported range. "
                        "Use a smaller image or enter the fields manually.",
                    )
                source.verify()

            with Image.open(BytesIO(data)) as source:
                oriented = ImageOps.exif_transpose(source)
                oriented.load()
                return oriented.convert("RGB")
    except OCRUploadError:
        raise
    except (Image.DecompressionBombError, Image.DecompressionBombWarning):
        raise OCRUploadError(
            422, "The image dimensions are outside the supported range."
        ) from None
    except (OSError, SyntaxError, ValueError):
        raise OCRUploadError(
            422, "The image could not be decoded. Continue with manual entry."
        ) from None


def _orange_components(
    image: Image.Image,
) -> tuple[tuple[int, int], list[_OrangeComponent], float]:
    """Find orange ECU accent components on a small preview without OCR."""
    preview = image.convert("RGB")
    preview.thumbnail(_CARD_DETECTION_MAX_SIZE, Image.Resampling.LANCZOS)
    width, height = preview.size
    pixels = preview.load()
    orange = bytearray(width * height)
    orange_count = sum_x = sum_y = sum_xx = sum_yy = sum_xy = 0
    for y in range(height):
        row_offset = y * width
        for x in range(width):
            red, green, blue = pixels[x, y]
            if (
                red > 145
                and 40 < green < 190
                and blue < 125
                and red - green > 35
                and green - blue > 20
            ):
                orange[row_offset + x] = 1
                orange_count += 1
                sum_x += x
                sum_y += y
                sum_xx += x * x
                sum_yy += y * y
                sum_xy += x * y

    visited = bytearray(width * height)
    components: list[_OrangeComponent] = []
    for start in range(width * height):
        if not orange[start] or visited[start]:
            continue
        queue = deque([start])
        visited[start] = 1
        area = 0
        x_min = x_max = start % width
        y_min = y_max = start // width
        sum_component_x = sum_component_y = 0
        sum_component_xx = sum_component_xy = 0
        while queue:
            index = queue.popleft()
            x, y = index % width, index // width
            area += 1
            sum_component_x += x
            sum_component_y += y
            sum_component_xx += x * x
            sum_component_xy += x * y
            x_min = min(x_min, x)
            x_max = max(x_max, x)
            y_min = min(y_min, y)
            y_max = max(y_max, y)
            for neighbor_x, neighbor_y in (
                (x - 1, y - 1),
                (x, y - 1),
                (x + 1, y - 1),
                (x - 1, y),
                (x + 1, y),
                (x - 1, y + 1),
                (x, y + 1),
                (x + 1, y + 1),
            ):
                if 0 <= neighbor_x < width and 0 <= neighbor_y < height:
                    neighbor = neighbor_y * width + neighbor_x
                    if orange[neighbor] and not visited[neighbor]:
                        visited[neighbor] = 1
                        queue.append(neighbor)
        if area >= 18:
            mean_component_x = sum_component_x / area
            mean_component_y = sum_component_y / area
            variance_x = sum_component_xx / area - mean_component_x**2
            covariance = sum_component_xy / area - mean_component_x * mean_component_y
            slope = covariance / variance_x if variance_x > 0 else 0.0
            components.append(
                _OrangeComponent(
                    area=area,
                    x0=x_min,
                    y0=y_min,
                    x1=x_max + 1,
                    y1=y_max + 1,
                    slope=slope,
                    intercept=mean_component_y - slope * mean_component_x,
                )
            )

    preview.close()
    angle = 0.0
    if orange_count:
        mean_x = sum_x / orange_count
        mean_y = sum_y / orange_count
        variance_x = sum_xx / orange_count - mean_x * mean_x
        variance_y = sum_yy / orange_count - mean_y * mean_y
        covariance = sum_xy / orange_count - mean_x * mean_y
        angle = degrees(0.5 * atan2(2 * covariance, variance_x - variance_y))
    return (width, height), components, angle


def _rail_groups(
    components: list[_OrangeComponent],
    *,
    axis: str,
    width: int,
    height: int,
) -> list[dict[str, float | int]]:
    """Group orange line fragments that share one card edge."""
    horizontal = axis == "horizontal"
    axis_size = height if horizontal else width
    minimum_length = max(14, int((width if horizontal else height) * 0.12))
    eligible: list[tuple[float, _OrangeComponent]] = []
    for component in components:
        line_length = (
            component.x1 - component.x0 if horizontal else component.y1 - component.y0
        )
        line_width = (
            component.y1 - component.y0 if horizontal else component.x1 - component.x0
        )
        if line_length >= minimum_length and line_length >= 2 * line_width:
            center = (
                (component.y0 + component.y1) / 2
                if horizontal
                else (component.x0 + component.x1) / 2
            )
            eligible.append((center, component))
    eligible.sort(key=lambda value: value[0])

    groups: list[list[tuple[float, _OrangeComponent]]] = []
    tolerance = max(4, int(axis_size * 0.045))
    for center, component in eligible:
        if not groups or abs(center - groups[-1][-1][0]) > tolerance:
            groups.append([(center, component)])
        else:
            groups[-1].append((center, component))

    result: list[dict[str, float | int]] = []
    for group in groups:
        components_in_group = [component for _, component in group]
        total_area = sum(component.area for component in components_in_group)
        result.append(
            {
                "center": sum(center * component.area for center, component in group)
                / total_area,
                "area": total_area,
                "x0": min(component.x0 for component in components_in_group),
                "y0": min(component.y0 for component in components_in_group),
                "x1": max(component.x1 for component in components_in_group),
                "y1": max(component.y1 for component in components_in_group),
                "slope": sum(
                    component.slope * component.area
                    for component in components_in_group
                )
                / total_area,
                "intercept": sum(
                    component.intercept * component.area
                    for component in components_in_group
                )
                / total_area,
            }
        )
    return result


def _detect_card_bounds(
    image: Image.Image,
) -> tuple[tuple[int, int, int, int], str] | None:
    """Locate a card from its paired orange ECU accent bands when practical."""
    (preview_width, preview_height), components, _ = _orange_components(image)
    if not components:
        return None

    candidates: list[
        tuple[float, str, dict[str, float | int], dict[str, float | int]]
    ] = []
    for axis in ("vertical", "horizontal"):
        groups = _rail_groups(
            components,
            axis=axis,
            width=preview_width,
            height=preview_height,
        )
        axis_size = preview_width if axis == "horizontal" else preview_height
        cross_size = preview_height if axis == "horizontal" else preview_width
        for first_index, first in enumerate(groups):
            for second in groups[first_index + 1 :]:
                separation = float(second["center"]) - float(first["center"])
                if separation < axis_size * 0.22 or separation > axis_size * 0.88:
                    continue
                overlap = (
                    min(int(first["y1"]), int(second["y1"]))
                    - max(int(first["y0"]), int(second["y0"]))
                    if axis == "vertical"
                    else min(int(first["x1"]), int(second["x1"]))
                    - max(int(first["x0"]), int(second["x0"]))
                )
                if overlap < cross_size * 0.16:
                    continue
                score = int(first["area"]) + int(second["area"]) + separation * 2
                candidates.append((score, axis, first, second))

    if not candidates:
        return None
    _, axis, first, second = max(candidates, key=lambda candidate: candidate[0])
    if axis == "vertical":
        span = int(second["center"]) - int(first["center"])
        x0 = int(first["x0"]) - int(span * 0.08)
        x1 = int(second["x1"]) + int(span * 0.08)
        y0 = min(int(first["y0"]), int(second["y0"]))
        y1 = max(int(first["y1"]), int(second["y1"]))
        margin = int((y1 - y0) * 0.08)
        y0 -= margin
        y1 += margin
    else:
        span = int(second["center"]) - int(first["center"])
        y0 = int(first["y0"]) - int(span * 0.08)
        y1 = int(second["y1"]) + int(span * 0.08)
        x0 = min(int(first["x0"]), int(second["x0"]))
        x1 = max(int(first["x1"]), int(second["x1"]))
        margin = int((x1 - x0) * 0.08)
        x0 -= margin
        x1 += margin

    scale_x = image.width / preview_width
    scale_y = image.height / preview_height
    bounds = (
        max(0, int(x0 * scale_x)),
        max(0, int(y0 * scale_y)),
        min(image.width, int(x1 * scale_x)),
        min(image.height, int(y1 * scale_y)),
    )
    crop_width = bounds[2] - bounds[0]
    crop_height = bounds[3] - bounds[1]
    area_ratio = crop_width * crop_height / (image.width * image.height)
    normalized_aspect = (
        crop_height / crop_width if axis == "vertical" else crop_width / crop_height
    )
    if not 0.08 <= area_ratio <= 0.92 or not 1.0 <= normalized_aspect <= 3.0:
        return None
    return bounds, axis


def _rectify_orange_bands(image: Image.Image) -> Image.Image:
    """Perspective-normalize a landscape crop using its two orange bands."""
    (preview_width, preview_height), components, _ = _orange_components(image)
    groups = _rail_groups(
        components,
        axis="horizontal",
        width=preview_width,
        height=preview_height,
    )
    groups.sort(key=lambda group: float(group["center"]))
    pairs = [
        (top, bottom)
        for index, top in enumerate(groups)
        for bottom in groups[index + 1 :]
        if float(bottom["center"]) - float(top["center"]) >= preview_height * 0.32
    ]
    if not pairs:
        return image.copy()
    top, bottom = max(
        pairs,
        key=lambda pair: int(pair[0]["area"]) + int(pair[1]["area"]),
    )

    scale_x = image.width / preview_width
    scale_y = image.height / preview_height
    pad_x = image.width * 0.025
    pad_y = image.height * 0.025
    top_left = max(0.0, float(top["x0"]) * scale_x - pad_x)
    top_right = min(image.width - 1.0, float(top["x1"]) * scale_x + pad_x)
    bottom_left = max(0.0, float(bottom["x0"]) * scale_x - pad_x)
    bottom_right = min(image.width - 1.0, float(bottom["x1"]) * scale_x + pad_x)
    top_slope = float(top["slope"])
    top_intercept = float(top["intercept"])
    bottom_slope = float(bottom["slope"])
    bottom_intercept = float(bottom["intercept"])
    upper_left = max(
        0.0,
        (top_slope * (top_left / scale_x) + top_intercept) * scale_y - pad_y,
    )
    upper_right = max(
        0.0,
        (top_slope * (top_right / scale_x) + top_intercept) * scale_y - pad_y,
    )
    lower_left = min(
        image.height - 1.0,
        (bottom_slope * (bottom_left / scale_x) + bottom_intercept) * scale_y + pad_y,
    )
    lower_right = min(
        image.height - 1.0,
        (bottom_slope * (bottom_right / scale_x) + bottom_intercept) * scale_y + pad_y,
    )
    output_width = int((top_right - top_left + bottom_right - bottom_left) / 2)
    output_height = int(((lower_left - upper_left) + (lower_right - upper_right)) / 2)
    if output_width < 100 or output_height < 60 or output_width < output_height:
        return image.copy()

    quad = (
        top_left,
        upper_left,
        bottom_left,
        lower_left,
        bottom_right,
        lower_right,
        top_right,
        upper_right,
    )
    return image.transform(
        (output_width, output_height),
        Image.Transform.QUAD,
        quad,
        resample=Image.Resampling.BICUBIC,
    )


def _deskew(image: Image.Image, axis: str) -> Image.Image:
    """Rotate the accent-band long axis to landscape and correct mild skew."""
    normalized = (
        image.rotate(90, expand=True, resample=Image.Resampling.BICUBIC)
        if axis == "vertical"
        else image.copy()
    )
    _, _, measured_angle = _orange_components(normalized)
    if abs(measured_angle) > 20:
        return normalized
    if abs(measured_angle) < 0.5:
        return normalized
    deskewed = normalized.rotate(
        measured_angle,
        expand=True,
        resample=Image.Resampling.BICUBIC,
    )
    normalized.close()
    return deskewed


def _preprocess_english_image(image: Image.Image) -> Image.Image:
    """Normalize local illumination, denoise gently, and enlarge small card text."""
    grayscale = ImageOps.grayscale(image)
    background_radius = max(12, min(32, min(grayscale.size) // 18))
    background = grayscale.filter(ImageFilter.GaussianBlur(background_radius))
    normalized = ImageChops.subtract(grayscale, background, offset=128)
    background.close()
    grayscale.close()
    processed = ImageOps.autocontrast(normalized, cutoff=0.5)
    normalized.close()
    denoised = processed.filter(ImageFilter.MedianFilter(size=3))
    processed.close()
    sharpened = denoised.filter(
        ImageFilter.UnsharpMask(radius=1.1, percent=110, threshold=3)
    )
    denoised.close()

    width, height = sharpened.size
    if max(width, height) < 1800 and width * height * 4 <= MAX_IMAGE_PIXELS:
        enlarged = sharpened.resize((width * 2, height * 2), Image.Resampling.LANCZOS)
        sharpened.close()
        return enlarged
    return sharpened


def _prepare_card_candidates(
    image: Image.Image, *, deadline: float | None = None
) -> list[Image.Image]:
    """Crop an ECU card and return bounded raw/rectified orientation candidates."""
    if deadline is not None:
        _check_processing_deadline(deadline)
    detection = _detect_card_bounds(image)
    if deadline is not None:
        _check_processing_deadline(deadline)
    if detection is None:
        sources = [image.copy()]
        rotations = (0, 90, 180, 270)
    else:
        bounds, axis = detection
        crop = image.crop(bounds)
        deskewed = _deskew(crop, axis)
        crop.close()
        rectified = _rectify_orange_bands(deskewed)
        sources = [deskewed, rectified]
        rotations = (0, 180)

    candidates: list[Image.Image] = []
    try:
        for source in sources:
            try:
                for rotation in rotations:
                    if deadline is not None:
                        _check_processing_deadline(deadline)
                    oriented = (
                        source.rotate(rotation, expand=True)
                        if rotation
                        else source.copy()
                    )
                    try:
                        candidates.append(_preprocess_english_image(oriented))
                        if deadline is not None:
                            _check_processing_deadline(deadline)
                    finally:
                        oriented.close()
            finally:
                source.close()
    except BaseException:
        for candidate in candidates:
            candidate.close()
        raise
    finally:
        for source in sources:
            source.close()
    return candidates


def _ocr_data(
    image: Image.Image,
    *,
    psm: int = 6,
    timeout_seconds: float = TESSERACT_TIMEOUT_SECONDS,
) -> dict[str, list[object]]:
    """Run local English Tesseract without exposing stderr or OCR text."""
    _configure_tesseract_data_directory()
    command = os.getenv("GRADTRACK_TESSERACT_CMD", "tesseract").strip()
    if not command:
        raise OCREngineUnavailableError from None
    pytesseract.pytesseract.tesseract_cmd = command
    try:
        return pytesseract.image_to_data(
            image,
            lang="eng",
            config=f"--oem 1 --psm {psm}",
            output_type=Output.DICT,
            timeout=timeout_seconds,
        )
    except pytesseract.TesseractNotFoundError:
        raise OCREngineUnavailableError from None
    except pytesseract.TesseractError:
        raise OCREngineUnavailableError from None
    except RuntimeError:
        raise OCRProcessingTimeoutError from None


def _ocr_lines(
    data: dict[str, list[object]],
) -> tuple[str, list[tuple[str, float, int]]]:
    """Build parser lines and retain word confidences only in memory."""
    lines: dict[tuple[object, object, object], list[tuple[str, float | None]]] = {}
    texts = data.get("text", [])
    confidences = data.get("conf", [])
    block_numbers = data.get("block_num", [])
    paragraph_numbers = data.get("par_num", [])
    line_numbers = data.get("line_num", [])

    for index, raw_text in enumerate(texts):
        if not isinstance(raw_text, str) or not raw_text.strip():
            continue
        key = (
            block_numbers[index],
            paragraph_numbers[index],
            line_numbers[index],
        )
        try:
            confidence = float(confidences[index])
        except (IndexError, TypeError, ValueError):
            confidence = None
        lines.setdefault(key, []).append((raw_text, confidence))

    raw_text = "\n".join(
        " ".join(word for word, _ in words) for words in lines.values()
    )
    word_confidences = [
        (word, confidence, line_index)
        for line_index, words in enumerate(lines.values())
        for word, confidence in words
        if confidence is not None and confidence >= 0
    ]
    return raw_text, word_confidences


def _field_confidence(
    raw_match: str | None,
    word_confidences: list[tuple[str, float, int]],
    *,
    line_index: int | None,
    is_student_number: bool = False,
) -> float | None:
    """Average Tesseract word confidence for words in one selected field."""
    if not raw_match or line_index is None:
        return None

    line_words = [
        (word, confidence)
        for word, confidence, candidate_line in word_confidences
        if candidate_line == line_index
    ]
    line_tokens = [
        (normalized_word, word_index)
        for word_index, (word, _) in enumerate(line_words)
        for normalized_word in normalize_name_for_comparison(word).split()
    ]

    def find_sequence(sequence: list[str], start: int = 0) -> int | None:
        for index in range(start, len(line_tokens) - len(sequence) + 1):
            actual = [token for token, _ in line_tokens[index : index + len(sequence)]]
            if actual == sequence:
                return index
        return None

    if is_student_number:
        candidates = STUDENT_ID_REGEX.findall(raw_match)
        if len(candidates) != 1:
            return None
        target = candidates[0]
        label_index = find_sequence(["student", "id"])
        value_start = (
            line_tokens[label_index + 1][1] + 1 if label_index is not None else 0
        )
        marker_start = label_index + 2 if label_index is not None else 0
        stop_markers = (
            ["student", "id"],
            ["name"],
            ["level"],
            ["faculty"],
            ["academic", "year"],
        )
        stop_indices = [
            index
            for marker in stop_markers
            if (index := find_sequence(marker, marker_start)) is not None
        ]
        value_stop = (
            line_tokens[min(stop_indices)][1] if stop_indices else len(line_words)
        )
        target_pattern = re.compile(
            rf"(?<![A-Za-z0-9-]){re.escape(target)}(?![A-Za-z0-9-])"
        )
        selected = [
            confidence
            for word, confidence in line_words[value_start:value_stop]
            if target_pattern.search(word) is not None
        ][:1]
    else:
        label_index = find_sequence(["name"])
        value_start = label_index + 1 if label_index is not None else 0
        stop_markers = (
            ["student", "id"],
            ["level"],
            ["faculty"],
            ["academic", "year"],
        )
        stop_indices = [
            index
            for marker in stop_markers
            if (index := find_sequence(marker, value_start)) is not None
        ]
        value_stop = min(stop_indices) if stop_indices else len(line_tokens)
        target_words = normalize_name_for_comparison(raw_match).split()
        target_index = find_sequence(target_words, value_start)
        if target_index is None or target_index + len(target_words) > value_stop:
            return None
        target_word_indices = {
            word_index
            for _, word_index in line_tokens[
                target_index : target_index + len(target_words)
            ]
        }
        selected = [
            confidence
            for word_index, (_, confidence) in enumerate(line_words)
            if word_index in target_word_indices
        ]

    if not selected:
        return None
    return round(min(100.0, max(0.0, mean(selected))) / 100.0, 3)


def _find_text_region(
    image: Image.Image, data: dict[str, list[object]]
) -> tuple[int, int, int, int] | None:
    """Locate the lines containing ECU Name/Student ID labels and their values."""
    texts = data.get("text", [])
    tops = data.get("top", [])
    lefts = data.get("left", [])
    widths = data.get("width", [])
    heights = data.get("height", [])
    blocks = data.get("block_num", [])
    paragraphs = data.get("par_num", [])
    line_numbers = data.get("line_num", [])
    lines: dict[tuple[object, object, object], list[int]] = {}
    line_tops: dict[tuple[object, object, object], int] = {}
    line_heights: dict[tuple[object, object, object], int] = {}
    for index, text in enumerate(texts):
        if not isinstance(text, str) or not text.strip():
            continue
        try:
            key = (blocks[index], paragraphs[index], line_numbers[index])
            top = int(tops[index])
            height = int(heights[index])
        except (IndexError, TypeError, ValueError):
            continue
        lines.setdefault(key, []).append(index)
        line_tops[key] = min(line_tops.get(key, top), top)
        line_heights[key] = max(line_heights.get(key, height), height)

    ordered_keys = sorted(lines, key=lambda key: line_tops[key])
    selected: set[tuple[object, object, object]] = set()
    for position, key in enumerate(ordered_keys):
        line_text = " ".join(str(texts[index]) for index in lines[key])
        if NAME_LABEL_REGEX.search(line_text) or ID_LABEL_REGEX.search(line_text):
            selected.add(key)
            if position + 1 < len(ordered_keys):
                next_key = ordered_keys[position + 1]
                gap = line_tops[next_key] - (line_tops[key] + line_heights[key])
                if gap <= max(4, line_heights[key] * 2):
                    selected.add(next_key)

    selected_indices = [index for key in selected for index in lines[key]]
    if not selected_indices:
        return None
    try:
        x0 = min(int(lefts[index]) for index in selected_indices)
        y0 = min(int(tops[index]) for index in selected_indices)
        x1 = max(int(lefts[index]) + int(widths[index]) for index in selected_indices)
        y1 = max(int(tops[index]) + int(heights[index]) for index in selected_indices)
        margin = max(8, int(mean(line_heights[key] for key in selected) * 2))
    except (IndexError, TypeError, ValueError):
        return None

    bounds = (
        max(0, x0 - margin),
        max(0, y0 - margin),
        min(image.width, x1 + margin),
        min(image.height, y1 + margin),
    )
    region_width = bounds[2] - bounds[0]
    region_height = bounds[3] - bounds[1]
    region_area = region_width * region_height
    image_area = image.width * image.height
    if (
        region_width < 100
        or region_height < 50
        or region_area < image_area * 0.025
        or region_area > image_area * 0.8
    ):
        return None
    return bounds


def _parsed_quality(
    parsed: ParsedFields, name_confidence: float | None, id_confidence: float | None
) -> tuple[int, float]:
    """Rank competing bounded OCR passes without treating confidence as probability."""
    values = int(parsed["full_name"] is not None) + int(
        parsed["student_number"] is not None
    )
    confidence = (name_confidence or 0.0) + (id_confidence or 0.0)
    if parsed["is_ambiguous"]:
        values -= 1
    return values, confidence


def _check_processing_deadline(deadline: float) -> None:
    """Stop bounded image and OCR work when its shared deadline has elapsed."""
    if monotonic() >= deadline:
        raise OCRProcessingTimeoutError


def process_university_id_image(data: bytes, media_type: str) -> OCRSuggestions:
    """Return reviewed-field suggestions; do not persist image or OCR output."""
    deadline = monotonic() + MAX_TOTAL_OCR_SECONDS
    image = _decode_valid_image(data, media_type)
    candidates: list[Image.Image] = []
    best: (
        tuple[
            tuple[int, float],
            Image.Image,
            dict[str, list[object]],
            ParsedFields,
            float | None,
            float | None,
        ]
        | None
    ) = None
    try:
        _check_processing_deadline(deadline)
        candidates = _prepare_card_candidates(image, deadline=deadline)
        for candidate in candidates:
            remaining = deadline - monotonic()
            if remaining <= 0:
                raise OCRProcessingTimeoutError
            engine_data = _ocr_data(candidate, timeout_seconds=remaining)
            _check_processing_deadline(deadline)
            raw_text, word_confidences = _ocr_lines(engine_data)
            parsed = parse_ocr_text(raw_text)
            name_confidence = _field_confidence(
                parsed["raw_name_match"],
                word_confidences,
                line_index=parsed["raw_name_line_index"],
            )
            number_confidence = _field_confidence(
                parsed["raw_id_match"],
                word_confidences,
                line_index=parsed["raw_id_line_index"],
                is_student_number=True,
            )
            quality = _parsed_quality(parsed, name_confidence, number_confidence)
            if best is None or quality > best[0]:
                best = (
                    quality,
                    candidate,
                    engine_data,
                    parsed,
                    name_confidence,
                    number_confidence,
                )
            if (
                parsed["full_name"] is not None
                and parsed["student_number"] is not None
                and not parsed["is_ambiguous"]
                and name_confidence is not None
                and name_confidence >= MIN_FIELD_CONFIDENCE
                and number_confidence is not None
                and number_confidence >= MIN_FIELD_CONFIDENCE
            ):
                break

        if best is None:
            raise OCREngineUnavailableError

        quality, best_image, best_data, parsed, name_confidence, number_confidence = (
            best
        )
        if (
            quality[0] < 2
            or name_confidence is None
            or name_confidence < MIN_FIELD_CONFIDENCE
            or number_confidence is None
            or number_confidence < MIN_FIELD_CONFIDENCE
        ) and monotonic() < deadline:
            remaining = deadline - monotonic()
            if remaining <= 0:
                raise OCRProcessingTimeoutError
            alternative = _ocr_data(best_image, psm=11, timeout_seconds=remaining)
            _check_processing_deadline(deadline)
            alternative_text, alternative_confidences = _ocr_lines(alternative)
            alternative_parsed = parse_ocr_text(alternative_text)
            alternative_name_confidence = _field_confidence(
                alternative_parsed["raw_name_match"],
                alternative_confidences,
                line_index=alternative_parsed["raw_name_line_index"],
            )
            alternative_id_confidence = _field_confidence(
                alternative_parsed["raw_id_match"],
                alternative_confidences,
                line_index=alternative_parsed["raw_id_line_index"],
                is_student_number=True,
            )
            parsed, name_confidence, number_confidence = _reconcile_parsed_fields(
                parsed,
                name_confidence,
                number_confidence,
                alternative_parsed,
                alternative_name_confidence,
                alternative_id_confidence,
            )

        roi_bounds = _find_text_region(best_image, best_data)
        roi_needed = (
            parsed["full_name"] is None
            or parsed["student_number"] is None
            or name_confidence is None
            or name_confidence < MIN_FIELD_CONFIDENCE
            or number_confidence is None
            or number_confidence < MIN_FIELD_CONFIDENCE
        )
        if roi_bounds is not None and roi_needed and monotonic() < deadline:
            roi = best_image.crop(roi_bounds)
            try:
                remaining = deadline - monotonic()
                if remaining <= 0:
                    raise OCRProcessingTimeoutError
                roi_data = _ocr_data(roi, timeout_seconds=remaining)
                _check_processing_deadline(deadline)
            finally:
                roi.close()
            roi_text, roi_confidences = _ocr_lines(roi_data)
            roi_parsed = parse_ocr_text(roi_text)
            roi_name_confidence = _field_confidence(
                roi_parsed["raw_name_match"],
                roi_confidences,
                line_index=roi_parsed["raw_name_line_index"],
            )
            roi_id_confidence = _field_confidence(
                roi_parsed["raw_id_match"],
                roi_confidences,
                line_index=roi_parsed["raw_id_line_index"],
                is_student_number=True,
            )
            parsed, name_confidence, number_confidence = _reconcile_parsed_fields(
                parsed,
                name_confidence,
                number_confidence,
                roi_parsed,
                roi_name_confidence,
                roi_id_confidence,
            )
    finally:
        for candidate in candidates:
            candidate.close()
        image.close()

    _check_processing_deadline(deadline)
    suggested_name = (
        parsed["full_name"]
        if name_confidence is not None and name_confidence >= MIN_FIELD_CONFIDENCE
        else None
    )
    suggested_number = (
        parsed["student_number"]
        if number_confidence is not None and number_confidence >= MIN_FIELD_CONFIDENCE
        else None
    )
    manual_entry_required = suggested_name is None or suggested_number is None
    message = (
        "Review or correct both suggestions before saving."
        if not manual_entry_required
        else "Some fields could not be read reliably. Enter or correct them manually."
    )
    return OCRSuggestions(
        suggested_full_name=suggested_name,
        suggested_student_number=suggested_number,
        full_name_confidence=name_confidence,
        student_number_confidence=number_confidence,
        manual_entry_required=manual_entry_required,
        message=message,
    )


class ParsedFields(TypedDict):
    full_name: str | None
    student_number: str | None
    raw_name_match: str | None
    raw_id_match: str | None
    raw_name_line_index: int | None
    raw_id_line_index: int | None
    is_name_ambiguous: bool
    is_student_number_ambiguous: bool
    is_ambiguous: bool


NAME_LABEL_REGEX = re.compile(r"(?<!\w)name\s*:", re.IGNORECASE)
ID_LABEL_REGEX = re.compile(r"(?<!\w)student\s+id\s*:", re.IGNORECASE)
OTHER_FIELD_LABEL_REGEX = re.compile(
    r"(?<!\w)(?:name|student\s+id|level|faculty|academic\s+year)\s*:",
    re.IGNORECASE,
)
STUDENT_ID_REGEX = re.compile(r"(?<![A-Za-z0-9-])[0-9]{1,40}(?![A-Za-z0-9-])")
_NAME_NOISE_WORDS = {
    "university",
    "faculty",
    "college",
    "department",
    "engineering",
    "science",
    "student",
    "name",
    "full",
    "card",
    "identity",
    "valid",
    "until",
    "expire",
    "expiry",
    "academic",
    "year",
    "serial",
    "barcode",
}


def normalize_name_for_comparison(text: str) -> str:
    """Normalize Latin name tokens for matching Tesseract confidence values."""
    normalized = unicodedata.normalize("NFKC", text).casefold()
    return " ".join(re.findall(r"[^\W\d_]+", normalized, flags=re.UNICODE))


def clean_name_candidate(candidate: str) -> str | None:
    """Accept only readable, multiword Latin-script full names."""
    candidate = unicodedata.normalize("NFKC", candidate).strip()
    if not candidate or any(char.isdigit() for char in candidate):
        return None
    for char in candidate:
        if char.isalpha():
            if "LATIN" not in unicodedata.name(char, ""):
                return None
        elif char not in " '-\u2019":
            return None

    candidate = re.sub(r"\s+", " ", candidate).strip(" '-\u2019")
    words = re.findall(r"[^\W\d_]+", candidate, flags=re.UNICODE)
    if len(words) < 2 or len(words) > 6:
        return None
    if any(word.casefold() in _NAME_NOISE_WORDS for word in words):
        return None
    return candidate


def _name_value_after_label(line: str, match: re.Match[str]) -> str:
    value = line[match.end() :].strip()
    next_field = OTHER_FIELD_LABEL_REGEX.search(value)
    if next_field is not None:
        value = value[: next_field.start()].strip()
    return value


def parse_ocr_text(raw_text: str) -> ParsedFields:
    """Extract only explicitly labeled English names and student ID numbers."""
    lines = [
        unicodedata.normalize("NFKC", line).strip()
        for line in raw_text.splitlines()
        if line.strip()
    ]
    name_candidates: dict[str, tuple[str, int]] = {}
    id_candidates: dict[str, tuple[str, int]] = {}

    for index, line in enumerate(lines):
        name_match = NAME_LABEL_REGEX.search(line)
        if name_match is not None:
            candidate_text = _name_value_after_label(line, name_match)
            candidate_line_index = index
            if not candidate_text and index + 1 < len(lines):
                candidate_text = lines[index + 1]
                candidate_line_index = index + 1
            candidate_name = clean_name_candidate(candidate_text)
            if candidate_name is not None:
                name_candidates.setdefault(
                    candidate_name, (candidate_text, candidate_line_index)
                )

        id_match = ID_LABEL_REGEX.search(line)
        if id_match is not None:
            value = line[id_match.end() :].strip()
            value_line_index = index
            next_field = OTHER_FIELD_LABEL_REGEX.search(value)
            if next_field is not None:
                value = value[: next_field.start()].strip()
            ids = STUDENT_ID_REGEX.findall(value)
            if not ids and not value and index + 1 < len(lines):
                value = lines[index + 1]
                value_line_index = index + 1
                next_field = OTHER_FIELD_LABEL_REGEX.search(value)
                if next_field is not None:
                    value = value[: next_field.start()].strip()
                ids = STUDENT_ID_REGEX.findall(value)
            for candidate in dict.fromkeys(ids):
                id_candidates.setdefault(candidate, (value, value_line_index))

    is_name_ambiguous = len(name_candidates) > 1
    is_student_number_ambiguous = len(id_candidates) > 1
    parsed_name, name_source = (
        next(iter(name_candidates.items()))
        if len(name_candidates) == 1
        else (None, None)
    )
    parsed_id, id_source = (
        next(iter(id_candidates.items())) if len(id_candidates) == 1 else (None, None)
    )
    raw_name_match, raw_name_line_index = name_source or (None, None)
    raw_id_match, raw_id_line_index = id_source or (None, None)

    return ParsedFields(
        full_name=parsed_name,
        student_number=parsed_id,
        raw_name_match=raw_name_match,
        raw_id_match=raw_id_match,
        raw_name_line_index=raw_name_line_index,
        raw_id_line_index=raw_id_line_index,
        is_name_ambiguous=is_name_ambiguous,
        is_student_number_ambiguous=is_student_number_ambiguous,
        is_ambiguous=is_name_ambiguous or is_student_number_ambiguous,
    )


def _reconcile_field(
    primary_value: str | None,
    primary_raw_match: str | None,
    primary_line_index: int | None,
    primary_confidence: float | None,
    primary_ambiguous: bool,
    alternative_value: str | None,
    alternative_raw_match: str | None,
    alternative_line_index: int | None,
    alternative_confidence: float | None,
    alternative_ambiguous: bool,
) -> tuple[str | None, str | None, int | None, float | None, bool]:
    """Select a consistent field read, preferring confidence only when safe."""
    if primary_value is not None and alternative_value is not None:
        if primary_value == alternative_value:
            if alternative_confidence is not None and (
                primary_confidence is None
                or alternative_confidence > primary_confidence
            ):
                return (
                    alternative_value,
                    alternative_raw_match,
                    alternative_line_index,
                    alternative_confidence,
                    False,
                )
            return (
                primary_value,
                primary_raw_match,
                primary_line_index,
                primary_confidence,
                False,
            )

        primary_confident = (
            primary_confidence is not None
            and primary_confidence >= MIN_FIELD_CONFIDENCE
        )
        alternative_confident = (
            alternative_confidence is not None
            and alternative_confidence >= MIN_FIELD_CONFIDENCE
        )
        if primary_confident != alternative_confident:
            if primary_confident:
                return (
                    primary_value,
                    primary_raw_match,
                    primary_line_index,
                    primary_confidence,
                    False,
                )
            return (
                alternative_value,
                alternative_raw_match,
                alternative_line_index,
                alternative_confidence,
                False,
            )
        return None, None, None, None, True

    if primary_ambiguous or alternative_ambiguous:
        confidence = max(
            (
                value
                for value in (primary_confidence, alternative_confidence)
                if value is not None
            ),
            default=None,
        )
        return None, None, None, confidence, True

    if primary_value is not None:
        return (
            primary_value,
            primary_raw_match,
            primary_line_index,
            primary_confidence,
            False,
        )
    if alternative_value is not None:
        return (
            alternative_value,
            alternative_raw_match,
            alternative_line_index,
            alternative_confidence,
            False,
        )

    confidence = max(
        (
            value
            for value in (primary_confidence, alternative_confidence)
            if value is not None
        ),
        default=None,
    )
    return None, None, None, confidence, primary_ambiguous or alternative_ambiguous


def _reconcile_parsed_fields(
    primary: ParsedFields,
    primary_name_confidence: float | None,
    primary_id_confidence: float | None,
    alternative: ParsedFields,
    alternative_name_confidence: float | None,
    alternative_id_confidence: float | None,
) -> tuple[ParsedFields, float | None, float | None]:
    """Reconcile independent OCR passes field by field without hiding conflicts."""
    merged = primary.copy()
    (
        merged["full_name"],
        merged["raw_name_match"],
        merged["raw_name_line_index"],
        name_confidence,
        merged["is_name_ambiguous"],
    ) = _reconcile_field(
        primary["full_name"],
        primary["raw_name_match"],
        primary["raw_name_line_index"],
        primary_name_confidence,
        primary["is_name_ambiguous"],
        alternative["full_name"],
        alternative["raw_name_match"],
        alternative["raw_name_line_index"],
        alternative_name_confidence,
        alternative["is_name_ambiguous"],
    )
    (
        merged["student_number"],
        merged["raw_id_match"],
        merged["raw_id_line_index"],
        id_confidence,
        merged["is_student_number_ambiguous"],
    ) = _reconcile_field(
        primary["student_number"],
        primary["raw_id_match"],
        primary["raw_id_line_index"],
        primary_id_confidence,
        primary["is_student_number_ambiguous"],
        alternative["student_number"],
        alternative["raw_id_match"],
        alternative["raw_id_line_index"],
        alternative_id_confidence,
        alternative["is_student_number_ambiguous"],
    )
    merged["is_ambiguous"] = (
        merged["is_name_ambiguous"] or merged["is_student_number_ambiguous"]
    )
    return merged, name_confidence, id_confidence
